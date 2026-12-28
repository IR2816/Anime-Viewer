import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:anime_viewer/models/jikan_anime_info.dart';
import 'package:anime_viewer/services/anime_api_service.dart';
import 'package:anime_viewer/theme/app_theme.dart';
import 'package:anime_viewer/widgets/jikan_info_modal.dart';

void main() {
  group('JikanAnimeInfo Model Tests', () {
    test('Parses full Jikan API response correctly', () {
      final jsonSample = {
        'mal_id': 52991,
        'url': 'https://myanimelist.net/anime/52991/Sousou_no_Frieren',
        'images': {
          'jpg': {
            'image_url':
                'https://cdn.myanimelist.net/images/anime/1015/138062.jpg',
            'large_image_url':
                'https://cdn.myanimelist.net/images/anime/1015/138062l.jpg',
          },
        },
        'trailer': {
          'youtube_id': 'qgQunxD0qMo',
          'url': 'https://www.youtube.com/watch?v=qgQunxD0qMo',
          'embed_url': 'https://www.youtube.com/embed/qgQunxD0qMo',
        },
        'title': 'Sousou no Frieren',
        'title_english': "Frieren: Beyond Journey's End",
        'title_japanese': 'è‘¬é€ã®ãƒ•ãƒªãƒ¼ãƒ¬ãƒ³',
        'type': 'TV',
        'source': 'Manga',
        'episodes': 28,
        'status': 'Finished Airing',
        'duration': '24 min per ep',
        'rating': 'PG-13 - Teens 13 or older',
        'score': 9.14,
        'scored_by': 450000,
        'rank': 1,
        'popularity': 52,
        'members': 900000,
        'favorites': 48000,
        'synopsis': 'The adventure is over but life goes on for an elf mage.',
        'background': 'Won the 14th Manga Taisho Award.',
        'season': 'fall',
        'year': 2023,
        'studios': [
          {'mal_id': 11, 'name': 'Madhouse'},
        ],
        'genres': [
          {'mal_id': 2, 'name': 'Adventure'},
          {'mal_id': 10, 'name': 'Fantasy'},
        ],
        'theme': {
          'openings': ['"Yuusha" by YOASOBI'],
          'endings': ['"Anytime Anywhere" by milet'],
        },
      };

      final info = JikanAnimeInfo.fromJson(jsonSample);

      expect(info.malId, 52991);
      expect(info.title, 'Sousou no Frieren');
      expect(info.displayTitle, "Frieren: Beyond Journey's End");
      expect(info.score, 9.14);
      expect(info.rank, 1);
      expect(info.popularity, 52);
      expect(info.episodes, 28);
      expect(info.year, 2023);
      expect(info.studios, ['Madhouse']);
      expect(info.genres, ['Adventure', 'Fantasy']);
      expect(info.openings, ['"Yuusha" by YOASOBI']);
      expect(info.endings, ['"Anytime Anywhere" by milet']);
      expect(info.trailerYoutubeId, 'qgQunxD0qMo');
      expect(
        info.bestImageUrl,
        'https://cdn.myanimelist.net/images/anime/1015/138062l.jpg',
      );
    });

    test('Parses JikanCharacter with Japanese voice actor', () {
      final jsonChar = {
        'character': {
          'mal_id': 183984,
          'name': 'Frieren',
          'images': {
            'jpg': {
              'image_url':
                  'https://cdn.myanimelist.net/images/characters/16/524346.jpg',
            },
          },
        },
        'role': 'Main',
        'voice_actors': [
          {
            'person': {
              'mal_id': 100,
              'name': 'Tanezaki, Atsumi',
              'images': {
                'jpg': {
                  'image_url':
                      'https://cdn.myanimelist.net/images/voiceactors/2/70417.jpg',
                },
              },
            },
            'language': 'Japanese',
          },
          {
            'person': {'name': 'Mallorie Rodak'},
            'language': 'English',
          },
        ],
      };

      final char = JikanCharacter.fromJson(jsonChar);
      expect(char.name, 'Frieren');
      expect(char.role, 'Main');
      expect(char.voiceActorName, 'Tanezaki, Atsumi');
      expect(char.voiceActorLanguage, 'Japanese');
    });
  });

  group('AnimeApiService Jikan Integration Tests', () {
    test('searchJikanAnime calls endpoint and decodes list', () async {
      final apiService = AnimeApiService()..resetTransientStateForTesting();
      apiService.httpClientForTesting = MockClient((request) async {
        if (request.url.path.contains('/v4/anime')) {
          return http.Response(
            json.encode({
              'data': [
                {
                  'mal_id': 1,
                  'title': 'Cowboy Bebop',
                  'score': 8.75,
                  'type': 'TV',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not found', 404);
      });

      final results = await apiService.searchJikanAnime('Cowboy Bebop');
      expect(results.length, 1);
      expect(results.first.title, 'Cowboy Bebop');
      expect(results.first.score, 8.75);
    });

    test(
      'findJikanInfoByTitle sanitizes complex provider title and matches result',
      () async {
        final apiService = AnimeApiService()..resetTransientStateForTesting();
        apiService.httpClientForTesting = MockClient((request) async {
          expect(
            request.url.queryParameters['q'],
            contains('Sousou no Frieren'),
          );
          return http.Response(
            json.encode({
              'data': [
                {
                  'mal_id': 52991,
                  'title': 'Sousou no Frieren',
                  'title_english': "Frieren: Beyond Journey's End",
                  'score': 9.14,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final matched = await apiService.findJikanInfoByTitle(
          '[Batch] Sousou no Frieren Episode 01-28 Subtitle Indonesia',
        );
        expect(matched, isNotNull);
        expect(matched!.malId, 52991);
        expect(matched.title, 'Sousou no Frieren');
      },
    );
  });

  group('Jikan Widgets Tests', () {
    testWidgets('JikanAnimeInfoCard renders with score and details', (
      tester,
    ) async {
      const mockInfo = JikanAnimeInfo(
        malId: 100,
        title: 'One Piece',
        imageUrl: 'https://example.com/onepiece.jpg',
        score: 8.72,
        rank: 55,
        type: 'TV',
        episodes: 1100,
        studios: ['Toei Animation'],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(body: JikanAnimeInfoCard(animeInfo: mockInfo)),
        ),
      );

      expect(find.text('MAL'), findsOneWidget);
      expect(find.text('8.72'), findsOneWidget);
      expect(find.text('• Rank #55'), findsOneWidget);
      expect(find.text('One Piece'), findsOneWidget);
      expect(find.text('Toei Animation • TV • 1100 Ep'), findsOneWidget);
    });
  });
}
