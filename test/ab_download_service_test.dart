import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:background_downloader/background_downloader.dart';
import 'package:anime_viewer/services/ab_download_service.dart';
import 'package:anime_viewer/services/anime_api_service.dart';
import 'package:flutter/foundation.dart';
import 'package:anime_viewer/screens/download_credits_screen.dart';
import 'package:flutter/material.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  final task = DownloadTask(
    taskId: 'ab_fixture',
    url: 'https://example.invalid/video.mp4',
    filename: 'video.mp4',
    metaData: '{"provider":"otakudesu","episodeId":"episode-1"}',
  );
  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AbDownloadService.channel, (call) async {
          calls.add(call);
          if (call.method == 'records') {
            return [
              {
                'taskJson': jsonEncode(task.toJson()),
                'status': 'running',
                'bytes': 50,
                'total': 100,
                'speed': 25,
              },
            ];
          }
          return true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AbDownloadService.channel, null);
  });
  test('AB records preserve metadata and map native byte progress', () async {
    final records = await AbDownloadService().records();
    expect(records.single.progress, 0.5);
    expect(records.single.expectedFileSize, 100);
    expect(records.single.status, TaskStatus.running);
    expect(records.single.task.metaData, task.metaData);
    expect(AbDownloadService.owns(records.single.task), isTrue);
    expect(
      AbDownloadService.owns(DownloadTask(url: 'https://example.invalid/old')),
      isFalse,
    );
  });
  test('Pause goes to AB bridge and reloads native records', () async {
    expect(await AbDownloadService().action('pause', task.taskId), isTrue);
    expect(calls.map((call) => call.method), ['pause', 'records']);
    expect(calls.first.arguments, {'taskId': 'ab_fixture'});
  });
  test(
    'Completed AB records do not emit duplicate progress on every snapshot',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AbDownloadService.channel, (call) async {
            if (call.method == 'records') {
              return [
                {
                  'taskJson': jsonEncode(task.toJson()),
                  'status': 'complete',
                  'bytes': 100,
                  'total': 100,
                  'speed': 0,
                },
              ];
            }
            return true;
          });
      final service = AbDownloadService();
      final updates = <TaskUpdate>[];
      final subscription = service.updates.listen(updates.add);
      await service.action('refresh', task.taskId);
      await service.action('refresh', task.taskId);
      await Future<void>.delayed(Duration.zero);
      expect(updates.whereType<TaskStatusUpdate>().length, 1);
      expect(updates.whereType<TaskProgressUpdate>().length, 1);
      await subscription.cancel();
    },
  );
  test('Legacy restart requires consent before any native operation', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final legacy = DownloadTask(url: 'https://example.invalid/old.mp4');
    await expectLater(
      AnimeApiService().retryDownload(legacy),
      throwsA(isA<AnimeApiException>()),
    );
    await expectLater(
      AnimeApiService().resumeDownload(legacy),
      throwsA(isA<AnimeApiException>()),
    );
    expect(calls, isEmpty);
  });
  testWidgets('Credit includes author, GitHub and bundled Apache license', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: DownloadCreditsScreen()));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('amir1376 dan para kontributor'),
      findsOneWidget,
    );
    expect(find.text('GitHub · amir1376/ab-download-manager'), findsOneWidget);
    expect(find.byType(SelectableText), findsOneWidget);
  });
}
