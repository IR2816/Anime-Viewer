import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/models/anime_provider.dart';
import 'package:anime_viewer/services/anime_api_service.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AnimeApiService service;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    service = AnimeApiService();
  });

  test(
    'Download Manager menolak playlist HLS sebelum enqueue native',
    () async {
      await expectLater(
        service.enqueueMediaDownload(
          url: 'https://video.example.test/master.m3u8',
          title: 'Episode HLS',
          quality: '720p',
          provider: 'otakudesu',
          episodeId: 'episode-hls',
        ),
        throwsA(
          isA<AnimeApiException>().having(
            (error) => error.message,
            'message',
            contains('playlist HLS'),
          ),
        ),
      );
    },
  );

  test('event Download Manager dapat didengar oleh beberapa layar', () {
    expect(service.downloadUpdates.isBroadcast, isTrue);
  });

  test('validasi download menolak halaman web dan menerima media', () {
    expect(
      AnimeApiService.downloadResponseValidationError(
        mimeType: 'text/html; charset=utf-8',
      ),
      contains('bukan file video'),
    );
    expect(
      AnimeApiService.downloadResponseValidationError(
        responseHeaders: {'content-type': 'application/json'},
      ),
      isNotNull,
    );
    expect(
      AnimeApiService.downloadResponseValidationError(mimeType: 'video/mp4'),
      isNull,
    );
    expect(
      AnimeApiService.downloadResponseValidationError(
        mimeType: 'application/octet-stream',
      ),
      isNull,
    );
  });

  test('model lokal menormalisasi angka rusak tanpa melempar exception', () {
    final item = WatchHistoryItem.fromJson({
      'animeId': 42,
      'episodeId': true,
      'progress': '2.5',
      'watchedTimestamp': '1234',
      'watchedDurationSeconds': '-20',
      'totalDurationSeconds': '3600',
    });

    expect(item.animeId, '42');
    expect(item.episodeId, 'true');
    expect(item.progress, 1.0);
    expect(item.watchedTimestamp, 1234);
    expect(item.watchedDurationSeconds, 0);
    expect(item.totalDurationSeconds, 3600);
  });

  test('parser detail melewati nested entry rusak secara aman', () {
    final detail = AnimeDetail.fromJson({
      'title': 'Parser Aman',
      'synopsis': <Object, Object>{
        'paragraphs': <Object?>['Paragraf satu', null, 2],
      },
      'episodeList': <Object?>[
        <Object, Object>{'slug': 'episode-1', 'title': 'Episode 1'},
        'entry-rusak',
      ],
      'recommendedAnimeList': <Object?>[null, 'entry-rusak'],
    }, 'parser-aman');

    expect(detail.synopsis, 'Paragraf satu\n\n2');
    expect(detail.episodeList.single.episodeId, 'episode-1');
    expect(detail.recommendedAnimeList, isEmpty);
  });

  group('Parser jadwal', () {
    test('membaca format API terbaru dengan data list dan snake_case', () {
      final result = service.parseScheduleResponse({
        'status': 'success',
        'data': [
          {
            'day': 'Senin',
            'anime_list': [
              {
                'title': 'Anime Baru',
                'slug': 'anime-baru',
                'url': '/anime/anime/anime-baru',
                'poster': 'https://example.com/poster.jpg',
              },
            ],
          },
        ],
      });

      expect(result, hasLength(1));
      expect(result.single.day, 'Senin');
      expect(result.single.animeList, hasLength(1));
      expect(result.single.animeList.single.animeId, 'anime-baru');
      expect(result.single.animeList.single.href, '/anime/anime/anime-baru');
      expect(result.single.animeList.single.provider, 'otakudesu');
    });

    test('tetap membaca format lama scheduleList dan animeList', () {
      final result = service.parseScheduleResponse({
        'data': {
          'scheduleList': [
            {
              'releaseDay': 'Selasa',
              'animeList': [
                {'title': 'Anime Lama', 'animeId': 'anime-lama'},
              ],
            },
          ],
        },
      });

      expect(result.single.day, 'Selasa');
      expect(result.single.animeList.single.title, 'Anime Lama');
    });

    test('menolak payload yang tidak memiliki daftar jadwal', () {
      expect(
        () => service.parseScheduleResponse({'data': 'tidak tersedia'}),
        throwsA(isA<AnimeApiException>()),
      );
    });
  });

  group('Parser genre', () {
    test('membaca genreList dari data map', () {
      final result = service.parseGenreResponse({
        'data': {
          'genreList': [
            {'title': 'Action', 'genreId': 'action'},
          ],
        },
      });

      expect(result.single.title, 'Action');
      expect(result.single.genreId, 'action');
    });

    test('membaca data genre yang langsung berupa list', () {
      final result = service.parseGenreResponse({
        'data': [
          {'name': 'Comedy', 'slug': 'comedy'},
        ],
      });

      expect(result.single.title, 'Comedy');
      expect(result.single.genreId, 'comedy');
    });
  });

  group('Provider multi-domain', () {
    test(
      'katalog mengaktifkan streaming lengkap atau provider khusus batch',
      () {
        expect(AnimeProviders.selectable, hasLength(13));
        expect(AnimeProviders.isSelectable('animekompi'), isTrue);
        expect(AnimeProviders.isSelectable('nekopoi'), isTrue);
        expect(AnimeProviders.byId('nekopoi').ageRestricted, isTrue);
        expect(AnimeProviders.byId('donghua').supportsHomePagination, isTrue);
        expect(AnimeProviders.byId('nekopoi').supportsHomePagination, isTrue);
        expect(
          AnimeProviders.byId('nekopoi').homePath(page: 2),
          '/anime/nekopoi/latest-hentai?page=2',
        );
        expect(AnimeProviders.isSelectable('kusonime'), isTrue);
        expect(AnimeProviders.byId('kusonime').downloadOnly, isTrue);
        expect(AnimeProviders.byId('kusonime').supportsStreaming, isFalse);
        expect(AnimeProviders.isSelectable('kura'), isFalse);
        expect(
          AnimeProviders.byId('animekompi').searchPath('one piece'),
          '/anime/animekompi/search?q=one%20piece&page=1',
        );
      },
    );

    test('home generik mengelompokkan latest, movie, dan popular', () {
      final result = service.parseProviderHomeResponse({
        'data': {
          'latest': [
            {
              'title': 'Anime Baru',
              'slug': 'anime-baru',
              'poster': 'poster.jpg',
            },
          ],
          'movies': [
            {'title': 'Film Anime', 'slug': 'film-anime', 'poster': 'film.jpg'},
          ],
          'popular': [
            {
              'title': 'Anime Populer',
              'slug': 'anime-populer',
              'poster': 'popular.jpg',
            },
          ],
        },
      }, provider: 'animekuindo');

      expect(result['primary']!.single.animeId, 'anime-baru');
      expect(result['secondary']!.single.animeId, 'film-anime');
      expect(result['featured']!.single.animeId, 'anime-populer');
      expect(result['primary']!.single.provider, 'animekuindo');
    });

    test('feed Anime Indo mengubah slug episode menjadi slug seri', () {
      final result = service.parseProviderHomeResponse({
        'data': [
          {
            'title': 'Dogulwang',
            'slug': 'dogulwang-episode-8',
            'poster': 'poster.jpg',
            'episode': '8',
          },
        ],
      }, provider: 'stream');

      expect(result['primary']!.single.animeId, 'dogulwang');
      expect(result['primary']!.single.episodes, '8');
      expect(result['primary']!.single.directEpisodeId, 'dogulwang-episode-8');
    });

    test('detail generik menormalkan alias Animekompi', () {
      final detail = service.parseGenericDetailResponse(
        {
          'data': {
            'title': 'Anime Kompi',
            'image': 'poster.jpg',
            'rating': '8.5',
            'genres': [
              {'name': 'Action', 'slug': 'action'},
            ],
            'episodes': [
              {
                'num': 2,
                'title': 'Episode 2',
                'slug': 'anime-kompi-episode-2',
                'url': '/episode/anime-kompi-episode-2',
              },
            ],
          },
        },
        animeId: 'anime-kompi',
        provider: 'animekompi',
      );

      expect(detail.poster, 'poster.jpg');
      expect(detail.score, '8.5');
      expect(detail.genres, ['Action']);
      expect(detail.episodeList.single.eps, 2);
      expect(detail.episodeList.single.provider, 'animekompi');
    });

    test('episode generik mengubah descriptor Winbu menjadi server ID', () {
      final episode = service.parseGenericEpisodeResponse(
        {
          'data': {
            'title': 'Episode 8',
            'streams': [
              {
                'resolution': '360p',
                'server': 'Blogspot',
                'data': {'post': '65512', 'nume': '1', 'type': 'schtml'},
              },
            ],
            'all_episodes': [
              {'title': 'Episode 8', 'id': 'episode-8', 'url': '/episode-8'},
            ],
          },
        },
        episodeId: 'episode-8',
        provider: 'winbu',
      );

      final server = episode.qualities.single.serverList.single;
      expect(server.title, 'Blogspot');
      expect(server.serverId, contains('65512'));
      expect(episode.episodeList.single.provider, 'winbu');
    });

    test('jadwal generik membaca map nama hari', () {
      final schedules = service.parseProviderScheduleResponse({
        'data': {
          'Senin': [
            {'title': 'Anime Senin', 'slug': 'anime-senin'},
          ],
        },
      }, provider: 'animasu');

      expect(schedules.single.day, 'Senin');
      expect(schedules.single.animeList.single.provider, 'animasu');
    });

    test('home Nekopoi membedakan seri dan episode standalone', () {
      final result = service.parseProviderHomeResponse({
        'data': {
          'recommended': [
            {'title': 'Rekomendasi Standalone', 'slug': 'standalone-yang-sama'},
          ],
          'latest_episodes': [
            {
              'title': 'Episode Baru',
              'slug': 'seri-uji-episode-2-subtitle-indonesia',
              'series_slug': 'seri-uji',
              'thumbnail': 'poster.jpg',
            },
          ],
          'latest_jav': [
            {
              'title': 'Rekomendasi Standalone',
              'slug': 'standalone-yang-sama',
              'thumbnail': 'same.jpg',
            },
            {
              'title': 'Konten kategori lain',
              'slug': 'konten-kategori-lain',
              'thumbnail': 'other.jpg',
            },
          ],
        },
      }, provider: 'nekopoi');

      expect(result['primary']!.single.animeId, 'seri-uji');
      expect(result['primary']!.single.poster, 'poster.jpg');
      expect(result['primary']!.single.provider, 'nekopoi');
      expect(
        result['primary']!.single.directEpisodeId,
        'seri-uji-episode-2-subtitle-indonesia',
      );
      expect(
        result['featured']!.single.directEpisodeId,
        'standalone-yang-sama',
      );
      final standalone = result['secondary']!.single;
      expect(standalone.animeId, 'konten-kategori-lain');
      expect(standalone.directEpisodeId, 'konten-kategori-lain');
      expect(
        AnimeItem.fromJson(standalone.toJson()).directEpisodeId,
        'konten-kategori-lain',
      );
    });

    test('hasil pencarian episode Nekopoi dibuka langsung sebagai episode', () {
      final result = service.parseProviderAnimeList({
        'data': [
          {
            'title': 'Episode Uji',
            'slug': 'seri-uji-episode-6-subtitle-indonesia',
          },
        ],
      }, provider: 'nekopoi');

      expect(
        result.single.directEpisodeId,
        'seri-uji-episode-6-subtitle-indonesia',
      );
      expect(result.single.animeId, 'seri-uji-episode-6-subtitle-indonesia');
    });

    test('kategori browse provider membentuk endpoint tanpa prefetch', () {
      final nekopoi = AnimeProviders.browseCategoriesFor('nekopoi');
      final jav = nekopoi.firstWhere((item) => item.id == 'latest_jav');
      final threeDimensional = nekopoi.firstWhere(
        (item) => item.id == '3d_hentai',
      );
      final series = nekopoi.firstWhere((item) => item.id == 'series');

      expect(jav.path(page: 3), '/anime/nekopoi/latest-jav?page=3');
      expect(jav.supportsPagination, isTrue);
      expect(
        threeDimensional.path(page: 9),
        '/anime/nekopoi/category/3d-hentai',
      );
      expect(threeDimensional.supportsPagination, isFalse);
      expect(series.path(page: 4), '/anime/nekopoi/hentai-list');
      expect(series.supportsPagination, isFalse);
    });

    test('kategori JAV Nekopoi menandai video standalone secara langsung', () {
      final result = service.parseProviderAnimeList(
        {
          'data': [
            {'title': 'Video JAV Uji', 'slug': 'video-jav-standalone'},
          ],
        },
        provider: 'nekopoi',
        sectionLabel: 'latest_jav',
      );

      expect(result.single.directEpisodeId, 'video-jav-standalone');
      expect(result.single.provider, 'nekopoi');

      final threeDimensional = service.parseProviderAnimeList(
        {
          'data': [
            {'title': 'Video 3D Uji', 'slug': 'video-3d-standalone'},
          ],
        },
        provider: 'nekopoi',
        sectionLabel: '3d_hentai',
      );
      expect(threeDimensional.single.directEpisodeId, 'video-3d-standalone');
    });

    test('detail dan download Nekopoi dinormalisasi secara terpisah', () {
      final detail = service.parseGenericDetailResponse(
        {
          'data': {
            'title': 'Seri Uji',
            'thumbnail': 'detail.jpg',
            'japan_name': 'Judul Jepang',
            'producer': 'Studio Uji',
            'genres': ['Fantasy'],
            'episodes': [
              {
                'title': 'Episode 1',
                'slug': 'seri-uji-episode-1-subtitle-indonesia',
              },
            ],
          },
        },
        animeId: 'seri-uji',
        provider: 'nekopoi',
      );
      final episode = service.parseGenericEpisodeResponse(
        {
          'data': {
            'title': 'Episode 1',
            'streams': [
              {'server': 'Stream A', 'url': 'https://stream.test/embed'},
            ],
            'downloads': [
              {
                'quality': '720p',
                'links': [
                  {'host': 'Host A', 'url': 'https://download.test/file'},
                ],
              },
            ],
          },
        },
        episodeId: 'seri-uji-episode-1-subtitle-indonesia',
        provider: 'nekopoi',
      );

      expect(detail.poster, 'detail.jpg');
      expect(detail.japaneseTitle, 'Judul Jepang');
      expect(detail.producers, 'Studio Uji');
      expect(episode.qualities.single.serverList.single.title, 'Stream A');
      expect(episode.downloadQualities.single.title, '720p');
      expect(
        episode.downloadQualities.single.serverList.single.directUrl,
        'https://download.test/file',
      );
    });
  });

  group('Perlindungan request', () {
    test(
      'provider tanpa pagination tidak mengulang request halaman satu',
      () async {
        var calls = 0;
        service.httpClientForTesting = MockClient((request) async {
          calls++;
          return http.Response('{}', 200);
        });

        final result = await service.getHomeForProvider('otakudesu', page: 2);

        expect(calls, 0);
        expect(result['primary'], isEmpty);
        expect(result['secondary'], isEmpty);
      },
    );

    test('pagination Nekopoi memakai satu request dan rute episode', () async {
      var calls = 0;
      Uri? requestedUri;
      service.httpClientForTesting = MockClient((request) async {
        calls++;
        requestedUri = request.url;
        return http.Response(
          '{"data":[{"title":"Episode Page 2","slug":"seri-page-episode-1"}]}',
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await service.getHomeForProvider('nekopoi', page: 2);

      expect(calls, 1);
      expect(requestedUri?.path, '/anime/nekopoi/latest-hentai');
      expect(requestedUri?.queryParameters['page'], '2');
      expect(result['primary']!.single.directEpisodeId, 'seri-page-episode-1');
    });

    test(
      'refresh manual URL yang sama memiliki cooldown tanpa request kedua',
      () async {
        var calls = 0;
        service.httpClientForTesting = MockClient((request) async {
          calls++;
          return http.Response(
            '{"status":"success","data":[]}',
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await service.getSchedule(forceRefresh: true);
        await expectLater(
          service.getSchedule(forceRefresh: true),
          throwsA(isA<AnimeApiException>()),
        );
        expect(calls, 1);
      },
    );

    test(
      'HTTP 429 mengaktifkan cooldown dan mencegah request lanjutan',
      () async {
        var calls = 0;
        service.httpClientForTesting = MockClient((request) async {
          calls++;
          return http.Response('', 429, headers: {'retry-after': '30'});
        });

        await expectLater(
          service.getGenres(forceRefresh: true),
          throwsA(isA<AnimeApiException>()),
        );
        expect(service.serverCooldownSeconds, greaterThan(0));
        expect(service.requestGateSeconds, greaterThan(0));
        await expectLater(
          service.getAnimeByGenre('action'),
          throwsA(isA<AnimeApiException>()),
        );
        expect(calls, 1);
      },
    );

    test(
      'Donghua home dan search membaca format respons terbaru tanpa data.animeList',
      () async {
        await StorageService().saveApiServerCooldown(null);
        service.resetTransientStateForTesting();
        service.httpClientForTesting = MockClient((request) async {
          if (request.url.path == '/anime/donghua/home/1') {
            return http.Response(
              '{"status":"success","latest_release":[{"title":"Battle Through the Heavens","slug":"btth","poster":"https://example.com/btth.jpg","status":"Ongoing"}],"completed_donghua":[{"title":"Renegade Immortal","slug":"renegade","poster":"https://example.com/ri.jpg","status":"Completed"}]}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/anime/donghua/search/battle/1') {
            return http.Response(
              '{"creator":"test","data":[{"title":"Battle Through the Heavens","slug":"btth","poster":"https://example.com/btth.jpg"}]}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 404);
        });

        final home = await service.getDonghuaHome(page: 1, forceRefresh: true);
        expect(home, hasLength(2));
        expect(home.first.title, 'Battle Through the Heavens');
        expect(home.first.provider, 'donghua');

        final search = await service.searchDonghua('battle', page: 1);
        expect(search, hasLength(1));
        expect(search.single.animeId, 'btth');
        expect(search.single.provider, 'donghua');

        final detail = service.parseDonghuaDetailResponse({
          'status': 'success',
          'title': 'Swallowed Star',
          'alter_title': 'Tunshi Xingkong',
          'poster': 'https://anichin.moe/poster.webp',
          'rating': '8.9',
          'episodes_count': '256',
          'genres': [
            {'name': 'Action'},
          ],
          'episodes_list': [
            {'episode': 'Episode 256', 'slug': 'swallowed-star-ep-256'},
          ],
        }, 'swallowed-star');
        expect(detail.title, 'Swallowed Star');
        expect(detail.score, '8.9');
        expect(detail.episodeList, hasLength(1));

        final ep = service.parseDonghuaEpisodeResponse({
          'status': 'success',
          'episode': 'Swallowed Star Episode 256',
          'streaming': {
            'main_url': {'name': 'Okru', 'url': 'https://ok.ru/videoembed/123'},
            'servers': [
              {'name': 'Okru', 'url': 'https://ok.ru/videoembed/123'},
            ],
          },
          'episodes_list': [
            {'episode': 'Episode 256', 'slug': 'swallowed-star-ep-256'},
          ],
        }, 'swallowed-star-ep-256');
        expect(ep.defaultStreamingUrl, 'https://ok.ru/videoembed/123');
        expect(ep.qualities, hasLength(1));
        expect(ep.qualities.first.serverList.single.title, 'Okru');
      },
    );

    test(
      'Anime Indo dan Donghub tidak membocorkan JSON mentah ke totalEpisodes',
      () {
        final streamDetail = service.parseGenericDetailResponse(
          {
            'data': {
              'title': 'Tantei wa Mou, Shindeiru. Season 2',
              'poster': 'https://example.com/poster.jpg',
              'episodes': [
                {'eps_title': 'Episode 1', 'eps_slug': 'tantei-ep-1'},
                {'eps_title': 'Episode 2', 'eps_slug': 'tantei-ep-2'},
              ],
            },
          },
          animeId: 'tantei-s2',
          provider: 'stream',
        );
        expect(streamDetail.totalEpisodes, '2');
        expect(streamDetail.episodeList.first.title, 'Episode 1');
        expect(streamDetail.episodeList.first.episodeId, 'tantei-ep-1');

        final donghubDetail = service.parseGenericDetailResponse(
          {
            'data': {
              'title': 'Spiritual Realm Walker',
              'poster': 'https://donghive.vip/poster.jpg',
              'episodes': [
                {
                  'episode': '01',
                  'title': 'Spiritual Realm Walker Episode 1',
                  'slug': 'srw-ep-1',
                },
              ],
            },
          },
          animeId: 'srw',
          provider: 'donghub',
        );
        expect(donghubDetail.totalEpisodes, '1');
        expect(donghubDetail.totalEpisodes, isNot(contains('{')));

        final donghuaHome = service.parseDonghuaHomeResponse({
          'latest_release': [
            {
              'title':
                  'Oriental Martial Academy Episode 25 Tamat Subtitle Indonesia',
              'slug':
                  'oriental-martial-academy-episode-25-tamat-subtitle-indonesia',
              'href':
                  '/donghua/episode/oriental-martial-academy-episode-25-tamat-subtitle-indonesia',
              'poster': 'https://anichin.moe/poster.webp',
              'current_episode': 'Ep 25',
            },
          ],
        });
        expect(donghuaHome.single.animeId, 'oriental-martial-academy');
        expect(
          donghuaHome.single.directEpisodeId,
          'oriental-martial-academy-episode-25-tamat-subtitle-indonesia',
        );
        expect(donghuaHome.single.episodes, '25');
      },
    );
  });
}
