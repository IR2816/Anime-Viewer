import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/widgets/featured_anime.dart';
import 'package:anime_viewer/widgets/shimmer_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shimmer/shimmer.dart';

void main() {
  for (final width in [320.0, 390.0, 768.0]) {
    testWidgets('Hero and loading states fit $width with large text', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 1000),
                disableAnimations: true,
                textScaler: const TextScaler.linear(1.8),
              ),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    FeaturedAnime(
                      item: AnimeItem(
                        title:
                            'Judul anime yang panjang untuk menguji tata letak banner',
                        poster: '',
                        animeId: 'test',
                        provider: 'kusonime',
                        episodes: '12',
                      ),
                    ),
                    const FeaturedAnimeSkeleton(),
                    const YtVideoCardSkeleton(),
                    const ShortsShelfSkeleton(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(Shimmer), findsNothing);
      expect(find.text('Lihat Batch'), findsOneWidget);
      expect(find.text('Tonton'), findsNothing);
      final title = tester.getRect(
        find.text('Judul anime yang panjang untuk menguji tata letak banner'),
      );
      final badge = tester.getRect(find.text('Kusonime'));
      expect(title.top, greaterThan(badge.bottom));
    });
  }
}
