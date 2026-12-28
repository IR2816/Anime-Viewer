import 'package:anime_viewer/screens/downloads_screen.dart';
import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [-1, 10485760]) {
    testWidgets('Kartu download menampilkan sumber dan ukuran $size', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var paused = false;
      final task = DownloadTask(
        url: 'https://files.example.com/video.mp4?token=secret',
        filename: 'video.mp4',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DownloadItemCard(
                record: TaskRecord(task, TaskStatus.running, 0.5, size),
                metadata: const {
                  'title':
                      'Anime dengan judul sangat panjang untuk layar kecil',
                  'provider': 'otakudesu',
                  'quality': '720p',
                },
                statusLabel: 'Mengunduh',
                statusColor: Colors.pink,
                publicPath: null,
                publishError: null,
                isInvalidContent: false,
                isPublishing: false,
                liveProgress: null,
                onOpen: () {},
                onPause: () => paused = true,
                onResume: () {},
                onRetry: () {},
                onPublish: () {},
                onCancel: () {},
                onRemove: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('files.example.com'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      expect(find.text('Otakudesu • 720p'), findsOneWidget);
      expect(
        find.text(size < 0 ? 'Ukuran belum diketahui' : '10.0 MB'),
        findsOneWidget,
      );
      await tester.tap(find.text('Jeda'));
      expect(paused, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
