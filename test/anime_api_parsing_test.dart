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

  group('Perlindungan request', () {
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
        await expectLater(
          service.getAnimeByGenre('action'),
          throwsA(isA<AnimeApiException>()),
        );
        expect(calls, 1);
      },
    );
  });
}
