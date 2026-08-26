import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:anime_viewer/main.dart';
import 'package:anime_viewer/services/anime_api_service.dart';
import 'package:anime_viewer/services/storage_service.dart';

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
}
