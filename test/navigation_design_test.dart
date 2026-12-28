import 'dart:io';
import 'package:flutter/services.dart';
import 'package:anime_viewer/widgets/yt_header.dart';
import 'package:anime_viewer/widgets/yt_bottom_nav.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    if (const bool.fromEnvironment('DESIGN_PREVIEW')) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
      final font = FontLoader('Preview')
        ..addFont(
          File(
            'C:/Windows/Fonts/segoeui.ttf',
          ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      await font.load();
    }
  });
  for (final width in [320.0, 390.0, 768.0]) {
    testWidgets('Header dan navbar muat pada lebar $width', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await StorageService().init();
      tester.view.physicalSize = Size(width, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      int selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true).copyWith(
            textTheme: ThemeData.dark().textTheme.apply(
              fontFamily: const bool.fromEnvironment('DESIGN_PREVIEW')
                  ? 'Preview'
                  : 'Ahem',
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: StatefulBuilder(
            builder: (context, update) => Scaffold(
              appBar: YtHeader(
                currentProvider: 'otakudesu',
                onProviderChanged: (_) {},
              ),
              body: const SizedBox.expand(),
              bottomNavigationBar: YtBottomNav(
                currentIndex: selected,
                onTabSelected: (value) => update(() => selected = value),
              ),
            ),
          ),
        ),
      );
      expect(find.text('AnimeTube'), findsOneWidget);
      expect(find.byTooltip('Ganti provider'), findsOneWidget);
      for (final label in ['Eksplor', 'Koleksi', 'Anda', 'Beranda']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(selected, 0);
      if (width == 390 && const bool.fromEnvironment('DESIGN_PREVIEW')) {
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile('goldens/navigation_chrome.png'),
        );
      }
    });
  }
}
