import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:anime_viewer/services/anime_api_service.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:anime_viewer/widgets/genre_links.dart';
import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/screens/anime_detail_screen.dart';

void main() {
  final requests = <Uri>[];
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    AnimeApiService().resetTransientStateForTesting();
    requests.clear();
    AnimeApiService().httpClientForTesting = MockClient((request) async {
      requests.add(request.url);
      return http.Response(
        jsonEncode({
          'data': request.url.path.endsWith('/genres')
              ? [
                  {'name': 'Action', 'slug': 'official-action-id'},
                ]
              : {'animeList': []},
        }),
        200,
      );
    });
  });

  Widget page(List<String> genres, {String provider = 'samehadaku'}) =>
      MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: Scaffold(
          body: GenreLinks(genres: genres, provider: provider),
        ),
      );

  testWidgets('Tags use official genre ID and same provider only after tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      page(['Action', ' action ', '', 'Fantasy', 'Drama', 'Comedy']),
    );
    expect(find.byType(ActionChip), findsNWidgets(4));
    expect(requests, isEmpty);
    await tester.tap(find.text('Action'));
    await tester.pumpAndSettle();
    expect(requests.length, 2);
    expect(requests.first.path, '/anime/samehadaku/genres');
    expect(
      requests.last.path,
      contains('/samehadaku/genres/official-action-id'),
    );
    expect(find.text('Genre: Action'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Unknown title never guesses a slug', (tester) async {
    await tester.pumpWidget(page(['Unknown']));
    await tester.tap(find.text('Unknown'));
    await tester.pumpAndSettle();
    expect(requests.length, 1);
    expect(find.textContaining('Genre tidak ditemukan'), findsOneWidget);
  });

  testWidgets('Series detail tags open genre results and return to series', (
    tester,
  ) async {
    AnimeApiService().httpClientForTesting = MockClient((request) async {
      requests.add(request.url);
      final path = request.url.path;
      return http.Response(
        jsonEncode({
          'data': path.contains('/anime/anime/')
              ? {
                  'title': 'Seri Tes',
                  'poster': '',
                  'genreList': [
                    {'title': 'Action'},
                  ],
                  'episodeList': [],
                  'synopsis': 'Sinopsis tes',
                }
              : path == '/anime/genre'
              ? {
                  'genreList': [
                    {'title': 'Action', 'genreId': 'official-id'},
                  ],
                }
              : {'animeList': []},
        }),
        200,
      );
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: AnimeDetailScreen(
          item: AnimeItem(
            title: 'Seri Tes',
            poster: '',
            animeId: 'series-genre-test',
            provider: 'otakudesu',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requests.length, 1);
    final chip = find.widgetWithText(ActionChip, 'Action');
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('Genre: Action'), findsOneWidget);
    expect(requests.last.path, '/anime/genre/official-id');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(AnimeDetailScreen), findsOneWidget);
    expect(requests.length, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('No metadata means no request and no invented tags', (
    tester,
  ) async {
    await tester.pumpWidget(page(['', ' ']));
    expect(find.byType(ActionChip), findsNothing);
    expect(requests, isEmpty);
  });
}
