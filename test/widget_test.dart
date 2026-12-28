import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:anime_viewer/main.dart';
import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/screens/anime_detail_screen.dart';
import 'package:anime_viewer/screens/explore_screen.dart';
import 'package:anime_viewer/screens/watch_screen.dart';
import 'package:anime_viewer/services/anime_api_service.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:anime_viewer/theme/app_theme.dart';
import 'package:anime_viewer/widgets/anime_video_card.dart';
import 'package:anime_viewer/widgets/yt_header.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    AnimeApiService().httpClientForTesting = MockClient((request) async {
      return http.Response(
        json.encode({
          'status': 'success',
          'data': {
            'ongoing': {'animeList': <dynamic>[]},
            'completed': {'animeList': <dynamic>[]},
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(const AnimeTubeApp());
    expect(find.text('AnimeTube'), findsWidgets);
  });

  testWidgets('request gate memblokir interaksi dan menampilkan countdown', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    await StorageService().acknowledgeRateLimitNotice();
    final apiService = AnimeApiService()..resetTransientStateForTesting();
    apiService.httpClientForTesting = MockClient((request) async {
      return http.Response(
        json.encode({
          'status': 'success',
          'data': {
            'ongoing': {'animeList': <dynamic>[]},
            'completed': {'animeList': <dynamic>[]},
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(const AnimeTubeApp());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    apiService.activateRequestGateForTesting(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Request API dijeda'), findsOneWidget);
    expect(find.text('Slot request berikutnya'), findsOneWidget);

    apiService.resetTransientStateForTesting();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Request API dijeda'), findsNothing);
  });

  testWidgets('picker sumber dapat dicari pada layar kecil', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          appBar: YtHeader(
            currentProvider: 'otakudesu',
            onProviderChanged: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Ganti provider'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih Sumber Anime'), findsOneWidget);
    expect(find.text('Otakudesu'), findsWidgets);

    await tester.enterText(find.byType(TextField).last, 'Animekompi');
    await tester.pump();
    expect(find.widgetWithText(ListTile, 'Animekompi'), findsOneWidget);
    expect(find.text('BELUM KOMPATIBEL'), findsNothing);
    await tester.enterText(find.byType(TextField).last, 'Kusonime');
    await tester.pump();
    expect(find.widgetWithText(ListTile, 'Kusonime'), findsOneWidget);
    expect(find.text('Download batch'), findsOneWidget);
    for (final name in ['Nimegami', 'Alqanime', 'Kuramanime']) {
      await tester.enterText(find.byType(TextField).last, name);
      await tester.pump();
      expect(find.widgetWithText(ListTile, name), findsNothing);
    }
  });

  testWidgets('provider 18+ meminta konfirmasi usia sebelum dipilih', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          appBar: YtHeader(
            currentProvider: 'otakudesu',
            onProviderChanged: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Ganti provider'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Nekopoi');
    await tester.pump();
    await tester.tap(find.widgetWithText(ListTile, 'Nekopoi'));
    await tester.pumpAndSettle();

    expect(find.text('Konten khusus dewasa'), findsOneWidget);
    expect(find.text('Saya berusia 18+'), findsOneWidget);
  });

  testWidgets('kartu anime baru tidak overflow pada layar sempit', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: ListView(
            children: [
              AnimeVideoCard(
                item: AnimeItem(
                  title:
                      'Judul Anime yang Sangat Panjang untuk Menguji Tampilan Kartu',
                  poster: '',
                  animeId: 'anime-uji',
                  episodes: '12',
                  latestReleaseDate: 'Hari ini',
                  provider: 'animekompi',
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('Buka anime'), findsOneWidget);
  });

  testWidgets('kartu tersimpan membuka detail seri dalam satu tap', (
    WidgetTester tester,
  ) async {
    final item = AnimeItem(
      title: 'Seri Tersimpan',
      poster: '',
      animeId: 'seri-tersimpan',
      directEpisodeId: 'seri-tersimpan-episode-4',
      provider: 'otakudesu',
    );
    AnimeApiService().httpClientForTesting = MockClient((request) async {
      return http.Response(
        json.encode({
          'status': 'success',
          'data': {
            'title': 'Seri Tersimpan',
            'animeId': 'seri-tersimpan',
            'episodeList': <dynamic>[],
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: AnimeVideoCard(item: item, openAsSavedSeries: true),
        ),
      ),
    );
    await tester.tap(find.byType(AnimeVideoCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(AnimeDetailScreen), findsOneWidget);
    expect(find.byType(WatchScreen), findsNothing);
  });

  testWidgets('detail standalone langsung membangun layar player', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    final requestedPaths = <String>[];
    final apiService = AnimeApiService()..resetTransientStateForTesting();
    apiService.httpClientForTesting = MockClient((request) async {
      requestedPaths.add(request.url.path);
      return http.Response(
        json.encode({
          'data': {
            'title': 'Video Standalone',
            'streams': <dynamic>[],
            'downloads': <dynamic>[],
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: AnimeDetailScreen(
          item: AnimeItem(
            title: 'Video Standalone',
            poster: '',
            animeId: 'video-standalone',
            directEpisodeId: 'video-standalone',
            provider: 'nekopoi',
          ),
          autoPlayFirstEpisode: true,
        ),
      ),
    );
    await tester.pump();
    for (var attempt = 0; attempt < 20 && requestedPaths.isEmpty; attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(WatchScreen), findsOneWidget);
    expect(requestedPaths.any((path) => path.contains('/detail/')), isFalse);
  });

  testWidgets('detail Nekopoi gagal otomatis beralih ke player', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    final requestedPaths = <String>[];
    final apiService = AnimeApiService()..resetTransientStateForTesting();
    apiService.httpClientForTesting = MockClient((request) async {
      requestedPaths.add(request.url.path);
      if (request.url.path.contains('/detail/')) {
        return http.Response('Not found', 404, reasonPhrase: 'Not Found');
      }
      return http.Response(
        json.encode({
          'data': {
            'title': 'Fallback Standalone',
            'streams': <dynamic>[],
            'downloads': <dynamic>[],
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: AnimeDetailScreen(
          item: AnimeItem(
            title: 'Fallback Standalone',
            poster: '',
            animeId: 'fallback-video-unique',
            provider: 'nekopoi',
          ),
        ),
      ),
    );
    for (var attempt = 0; attempt < 20; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find.byType(WatchScreen).evaluate().isNotEmpty) break;
    }

    expect(
      requestedPaths,
      contains('/anime/nekopoi/detail/fallback-video-unique'),
    );
    expect(find.byType(WatchScreen), findsOneWidget);
  });

  testWidgets('item katalog otomatis membuka episode pertama', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    final requestedPaths = <String>[];
    final apiService = AnimeApiService()..resetTransientStateForTesting();
    apiService.httpClientForTesting = MockClient((request) async {
      requestedPaths.add(request.url.path);
      if (request.url.path.contains('/anime/anime/')) {
        return http.Response(
          json.encode({
            'data': {
              'title': 'Seri Otomatis',
              'poster': '',
              'episodeList': [
                {
                  'title': 'Episode Terbaru',
                  'episodeId': 'seri-otomatis-episode-12',
                },
                {
                  'title': 'Seri Otomatis Episode 2',
                  'episodeId': 'seri-otomatis-episode-2',
                },
                {
                  'title': 'Seri Otomatis Episode 1',
                  'episodeId': 'seri-otomatis-episode-1',
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        json.encode({
          'data': {
            'title': 'Episode Terbaru',
            'server': {'qualities': <dynamic>[]},
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: AnimeDetailScreen(
          item: AnimeItem(
            title: 'Seri Otomatis',
            poster: '',
            animeId: 'seri-otomatis',
          ),
          autoPlayFirstEpisode: true,
        ),
      ),
    );
    for (var attempt = 0; attempt < 20; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find.byType(WatchScreen).evaluate().isNotEmpty) break;
    }

    expect(requestedPaths, contains('/anime/anime/seri-otomatis'));
    expect(find.byType(WatchScreen), findsOneWidget);
    expect(
      tester.widget<WatchScreen>(find.byType(WatchScreen)).episodeSlug,
      'seri-otomatis-episode-1',
    );
    expect(
      requestedPaths,
      isNot(contains('/anime/episode/seri-otomatis-episode-12')),
    );
  });

  testWidgets('kategori Nekopoi tetap responsif pada layar sempit', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(
          body: ExploreScreen(provider: 'nekopoi', isActive: false),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Kategori'), findsOneWidget);
    expect(find.text('Genre'), findsOneWidget);
    expect(find.text('Jadwal'), findsOneWidget);
    expect(find.text('JAV / 3D Terbaru'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
