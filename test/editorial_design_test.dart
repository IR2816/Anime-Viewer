import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/screens/library_screen.dart';
import 'package:anime_viewer/screens/settings_screen.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:anime_viewer/widgets/featured_anime.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Sorotan tetap muat pada layar kecil dan teks besar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: SingleChildScrollView(
              child: FeaturedAnime(
                item: AnimeItem(
                  title:
                      'Petualangan panjang menuju dunia baru bersama teman-teman',
                  poster: '',
                  animeId: 'sample',
                  episodes: '12',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Tonton'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Profil memisahkan aktivitas, pustaka, dan setelan', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: LibraryScreen(
            currentProvider: 'otakudesu',
            onProviderChanged: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Ruang saya'), findsOneWidget);
    expect(find.text('Download Manager'), findsNothing);
    await tester.tap(find.text('Pustaka'));
    await tester.pumpAndSettle();
    expect(find.text('Download Manager'), findsOneWidget);
    await tester.tap(find.byTooltip('Buka Setelan'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Download Manager'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Download Manager'), findsOneWidget);
  });

  testWidgets(
    'Setelan layar kecil menyimpan autoplay dan menampilkan semua kelompok',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      await StorageService().init();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: SettingsScreen(
            currentProvider: 'otakudesu',
            onProviderChanged: (_) {},
          ),
        ),
      );
      final list = find.byKey(const PageStorageKey('settings-list'));
      for (final title in [
        'Pemutaran',
        'Unduhan & penyimpanan',
        'Tampilan & aksesibilitas',
        'Sesi & privasi',
        'Cadangkan & Pulihkan',
      ]) {
        await tester.scrollUntilVisible(
          find.text(title),
          150,
          scrollable: find
              .descendant(of: list, matching: find.byType(Scrollable))
              .last,
        );
        expect(find.text(title), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.scrollUntilVisible(
        find.text('Pemutaran'),
        -180,
        scrollable: find
            .descendant(of: list, matching: find.byType(Scrollable))
            .last,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text('Pemutaran')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pemutaran'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Autoplay episode berikutnya'));
      await tester.pumpAndSettle();
      final previous = StorageService().getAutoplayNext();
      await tester.tap(find.text('Autoplay episode berikutnya'));
      await tester.pumpAndSettle();
      expect(StorageService().getAutoplayNext(), !previous);
      expect(tester.takeException(), isNull);
    },
  );
}
