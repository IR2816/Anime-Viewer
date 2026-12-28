import 'dart:async';

import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/services/anime_api_service.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  test(
    'Request identik bergabung dan cache tetap tersedia selama cooldown',
    () async {
      var calls = 0;
      final response = Completer<http.Response>();
      api.httpClientForTesting = MockClient((_) {
        calls++;
        return response.future;
      });
      final a = api.getOtakudesuHome();
      final b = api.getOtakudesuHome();
      await Future<void>.delayed(Duration.zero);
      response.complete(http.Response('{"data":{}}', 200));
      await Future.wait([a, b]);
      expect(calls, 1);
      api.httpClientForTesting = MockClient((_) async {
        calls++;
        return http.Response('', 429, headers: {'retry-after': '600'});
      });
      await expectLater(api.getGenres(), throwsA(isA<AnimeApiException>()));
      await api.getOtakudesuHome();
      expect(calls, 2);
      expect(api.serverCooldownSeconds, greaterThan(300));
      api.resetTransientStateForTesting();
      await expectLater(api.getSchedule(), throwsA(isA<AnimeApiException>()));
      expect(calls, 2, reason: 'Cooldown persisted across service restoration');
    },
  );

  test('Maksimal dua request aktif; antrean mengecek ulang 429', () async {
    final replies = <Completer<http.Response>>[];
    api.httpClientForTesting = MockClient((_) {
      final reply = Completer<http.Response>();
      replies.add(reply);
      return reply.future;
    });
    final results = <Object>[];
    Future<void> capture(Future<Object?> request) async {
      try {
        await request;
      } catch (e) {
        results.add(e);
      }
    }

    final work = [
      capture(api.getOtakudesuHome()),
      capture(api.getGenres()),
      capture(api.getSchedule()),
    ];
    await Future<void>.delayed(Duration.zero);
    expect(replies.length, 2);
    replies.first.complete(
      http.Response('', 429, headers: {'retry-after': '60'}),
    );
    await Future<void>.delayed(Duration.zero);
    replies[1].complete(http.Response('{"data":{"genreList":[]}}', 200));
    await Future.wait(work);
    expect(replies.length, 2);
    expect(results.whereType<AnimeApiException>().length, 2);
  });

  test('Retry-After menerima tanggal HTTP dan nilai rusak memakai default', () {
    expect(
      AnimeApiService.retryAfterSeconds(
        'Sun, 27 Sep 2026 12:01:00 GMT',
        now: DateTime.utc(2026, 9, 27, 12),
      ),
      60,
    );
    expect(AnimeApiService.retryAfterSeconds('invalid'), 60);
    expect(AnimeApiService.retryAfterSeconds('0'), 1);
    expect(AnimeApiService.retryAfterSeconds('900'), 900);
  });

  test(
    'Kegagalan server tidak di-retry otomatis dan antrean dilepas',
    () async {
      var calls = 0;
      api.httpClientForTesting = MockClient((_) async {
        calls++;
        return http.Response('', 503);
      });
      for (var i = 1; i <= 4; i++) {
        await expectLater(
          api.getOngoingAnime(page: i),
          throwsA(isA<AnimeApiException>()),
        );
      }
      expect(calls, 4);
    },
  );

  testWidgets('Timeout membatalkan transport tanpa retry', (tester) async {
    final client = _HangingClient();
    api.httpClientForTesting = client;
    Object? failure;
    final request = api.getSchedule().catchError((Object error) {
      failure = error;
      return <ScheduleDay>[];
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    await request;
    expect(failure, isA<TimeoutException>());
    expect(client.aborted, isTrue);
    expect(client.calls, 1);
  });

  test(
    'Jikan request identik dideduplikasi dan 429 mengaktifkan cooldown',
    () async {
      var calls = 0;
      final reply = Completer<http.Response>();
      api.httpClientForTesting = MockClient((_) {
        calls++;
        return reply.future;
      });

      final a = api.searchJikanAnime('Frieren');
      final b = api.searchJikanAnime('Frieren');
      await Future<void>.delayed(Duration.zero);
      reply.complete(http.Response('{"data":[]}', 200));
      await Future.wait([a, b]);
      expect(calls, 1);

      api.httpClientForTesting = MockClient((_) async {
        calls++;
        return http.Response('', 429, headers: {'retry-after': '5'});
      });
      await expectLater(
        api.searchJikanAnime('Naruto'),
        throwsA(isA<AnimeApiException>()),
      );
      await expectLater(
        api.searchJikanAnime('Bleach'),
        throwsA(isA<AnimeApiException>()),
      );
      expect(
        calls,
        2,
        reason: 'Cooldown Jikan harus mencegah request lanjutan',
      );
    },
  );

  test('Jikan request identik dideduplikasi dan 429 mengaktifkan cooldown', () async {
    var calls = 0;
    final reply = Completer<http.Response>();
    api.httpClientForTesting = MockClient((_) {
      calls++;
      return reply.future;
    });

    final a = api.searchJikanAnime('Frieren');
    final b = api.searchJikanAnime('Frieren');
    await Future<void>.delayed(Duration.zero);
    reply.complete(http.Response('{"data":[]}', 200));
    await Future.wait([a, b]);
    expect(calls, 1);

    api.httpClientForTesting = MockClient((_) async {
      calls++;
      return http.Response('', 429, headers: {'retry-after': '5'});
    });
    await expectLater(
      api.searchJikanAnime('Naruto'),
      throwsA(isA<AnimeApiException>()),
    );
    await expectLater(
      api.searchJikanAnime('Bleach'),
      throwsA(isA<AnimeApiException>()),
    );
    expect(calls, 2, reason: 'Cooldown Jikan harus mencegah request lanjutan');
  });
}

class _HangingClient extends http.BaseClient {
  bool aborted = false;
  int calls = 0;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    calls++;
    final result = Completer<http.StreamedResponse>();
    (request as http.Abortable).abortTrigger!.then((_) {
      aborted = true;
      result.completeError(http.RequestAbortedException(request.url));
    });
    return result.future;
  }
}
