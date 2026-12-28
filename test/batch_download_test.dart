import 'dart:convert';

import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/models/anime_provider.dart';
import 'package:anime_viewer/models/batch_download.dart';
import 'package:anime_viewer/screens/anime_detail_screen.dart';
import 'package:anime_viewer/screens/watch_screen.dart';
import 'package:anime_viewer/services/anime_api_service.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:anime_viewer/utils/download_file_type.dart';
import 'package:anime_viewer/widgets/batch_detail_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Shape verified against the public API; links intentionally use test domains.
final fixture = {
  'status': 'success',
  'detail': {
    'title': 'Anime Batch',
    'poster': '',
    'info': {
      'japanese': 'Title',
      'type': 'TV Series',
      'total_episode': '12',
      'score': '6.80',
    },
    'genres': <Object>[],
    'synopsis': 'Sinopsis batch.',
    'download_links': [
      {
        'resolution': 'Download Anime Batch',
        'links': [
          {'host': 'Host A', 'url': 'https://files.example/Anime_720p.rar'},
          {'host': 'Host B', 'url': 'https://host.example/u/opaque'},
          {'host': 'Host B', 'url': 'https://host.example/u/opaque'},
          {'host': 'Bad', 'url': 'javascript:alert(1)'},
          null,
        ],
      },
      {'links': 'malformed'},
      null,
    ],
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AnimeApiService api;
  final storage = StorageService();
  setUpAll(() async {
    api = AnimeApiService();
    SharedPreferences.setMockInitialValues({});
    await storage.init();
  });
  setUp(() async {
    await storage.saveApiServerCooldown(null);
    await storage.saveApiRequestTimestamps([]);
    api.resetTransientStateForTesting();
  });
  AnimeDetail parse() => api.parseGenericDetailResponse(
    fixture,
    animeId: 'batch',
    provider: 'kusonime',
  );

  test(
    'Batch parsing preserves metadata, validates URLs, never invents episodes',
    () async {
      final detail = parse();
      expect(detail.episodeList, isEmpty);
      expect(detail.totalEpisodes, '12');
      expect(detail.score, '6.80');
      expect(detail.batchDownloads, hasLength(2));
      expect(detail.batchDownloads.first.quality, '720p');
      expect(detail.batchDownloads.last.quality, 'Kualitas belum diketahui');
      final restored = AnimeDetail.fromJson(
        detail.toJson(),
        'batch',
        provider: 'kusonime',
      );
      expect(restored.batchDownloads.last.url, detail.batchDownloads.last.url);
      await storage.saveDetailSnapshot(detail);
      expect(
        storage.getDetailSnapshot('kusonime', 'batch')!.batchDownloads,
        hasLength(2),
      );
      expect(
        () => api.parseGenericDetailResponse(
          {'status': 'error'},
          animeId: 'x',
          provider: 'kusonime',
        ),
        throwsA(isA<AnimeApiException>()),
      );
      expect(BatchDownload.fromList('broken'), isEmpty);
    },
  );

  test(
    'Home and search list are series; endpoint requests remain explicit',
    () async {
      final response = {
        'status': 'success',
        'anime_list': [
          {'title': 'Anime Batch', 'slug': 'batch', 'poster': ''},
        ],
      };
      final home = api.parseProviderHomeResponse(
        response,
        provider: 'kusonime',
      );
      expect(home['primary']!.single.directEpisodeId, isNull);
      expect(
        api
            .parseProviderAnimeList(response, provider: 'kusonime')
            .single
            .provider,
        'kusonime',
      );
      final requests = <String>[];
      api.httpClientForTesting = MockClient((request) async {
        requests.add(request.url.path);
        return http.Response(jsonEncode(fixture), 200);
      });
      await api.getDetailForProvider('batch-network', provider: 'kusonime');
      await expectLater(
        api.getEpisodeForProvider('batch-network', provider: 'kusonime'),
        throwsA(isA<AnimeApiException>()),
      );
      expect(requests, ['/anime/kusonime/detail/batch-network']);
      expect(AnimeProviders.byId('kusonime').supportsStreaming, isFalse);
    },
  );

  test('Archive and unknown batch files are never treated as MP4', () {
    expect(
      downloadExtension('https://host.example/a.rar?token=x', batch: true),
      '.rar',
    );
    expect(downloadExtension('https://host.example/id', batch: true), '.bin');
    expect(
      downloadExtension('https://host.example/id', batch: true, hint: '.zip'),
      '.zip',
    );
    expect(
      downloadExtension('https://host.example/id', batch: true, hint: '.exe'),
      '.bin',
    );
    expect(isPlayableDownload('a.rar', {}), isFalse);
    expect(isPlayableDownload('a.mp4', {'downloadKind': 'batch'}), isFalse);
    expect(isPlayableDownload('a.mp4', {}), isTrue);
  });

  testWidgets(
    'Batch UI scrolls on narrow display, saves series, has no player',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final item = AnimeItem(
        title: 'Anime Batch',
        poster: '',
        animeId: 'batch',
        provider: 'kusonime',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BatchDetailView(item: item, detail: parse()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Detail batch'), findsOneWidget);
      expect(find.text('Tonton'), findsNothing);
      await tester.tap(find.text('Simpan seri'));
      await tester.pumpAndSettle();
      expect(storage.isSubscribed('batch', provider: 'kusonime'), isTrue);
      await tester.scrollUntilVisible(find.text('Host B'), 180);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Host B'));
      await tester.pumpAndSettle();
      expect(find.text('Format file batch'), findsOneWidget);
      expect(find.byType(WatchScreen), findsNothing);
    },
  );

  testWidgets('Autoplay detail entry cannot turn a batch into a WatchScreen', (
    tester,
  ) async {
    var count = 0;
    api.httpClientForTesting = MockClient((request) async {
      count++;
      expect(request.url.path, '/anime/kusonime/detail/autoplay-batch');
      return http.Response(jsonEncode(fixture), 200);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: AnimeDetailScreen(
          item: AnimeItem(
            title: 'Anime Batch',
            poster: '',
            animeId: 'autoplay-batch',
            provider: 'kusonime',
            directEpisodeId: 'stale-episode',
          ),
          autoPlayFirstEpisode: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BatchDetailView), findsOneWidget);
    expect(find.byType(WatchScreen), findsNothing);
    expect(count, 1);
  });
}
