import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:anime_viewer/widgets/anime_video_card.dart';
import 'package:anime_viewer/widgets/yt_filter_chips.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final scale in [1.0, 1.8]) {
    testWidgets('Kartu dan filter rapi pada 320px, skala $scale', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await StorageService().init();
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var tapped = false;
      var selection = '';
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 1000),
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
              child: ListView(
                children: [
                  YtFilterChips(
                    categories: const ['Semua', 'Terbaru', 'Pilihan'],
                    selectedCategory: 'Semua',
                    onSelected: (value) => selection = value,
                  ),
                  AnimeVideoCard(
                    item: AnimeItem(
                      title:
                          'Petualangan anime dengan judul panjang yang perlu tetap terbaca',
                      animeId: 'demo',
                      poster: '',
                      provider: 'kusonime',
                      episodes: '1 sampai 24',
                    ),
                    onTap: () => tapped = true,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Unduhan batch'), findsOneWidget);
      expect(find.text('Lihat batch'), findsOneWidget);
      final optionSize = tester.getSize(find.byTooltip('Opsi anime'));
      expect(optionSize.width, greaterThanOrEqualTo(48));
      expect(optionSize.height, greaterThanOrEqualTo(48));
      expect(
        tester
            .widget<AnimatedContainer>(find.byType(AnimatedContainer).first)
            .duration,
        Duration.zero,
      );
      await tester.tap(find.text('Terbaru'));
      expect(selection, 'Terbaru');
      await tester.tap(find.text('Lihat batch'));
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
