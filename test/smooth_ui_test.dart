import 'package:anime_viewer/theme/app_page_transitions.dart';
import 'package:anime_viewer/utils/image_helper.dart';
import 'package:anime_viewer/widgets/dated_download_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sticky_header/flutter_sticky_header.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Poster decode is bounded and reduced motion disables image and route fades',
    (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              devicePixelRatio: 3,
              disableAnimations: true,
            ),
            child: Builder(
              builder: (value) {
                context = value;
                return const Text('ready');
              },
            ),
          ),
        ),
      );
      expect(ImageHelper.decodeWidth(context, 88), 320);
      expect(ImageHelper.decodeWidth(context, 4000), 1024);
      expect(ImageHelper.fadeDuration(context), Duration.zero);
      const child = Text('route');
      expect(
        const AppPageTransitions().buildTransitions(
          MaterialPageRoute<void>(builder: (_) => child),
          context,
          const AlwaysStoppedAnimation(0.2),
          const AlwaysStoppedAnimation(0.0),
          child,
        ),
        same(child),
      );
    },
  );

  testWidgets('Downloads group by day with sticky headers and lazy rows', (
    tester,
  ) async {
    final today = DateTime.now();
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    var builds = 0;
    final items = List.generate(100, (i) => i < 2 ? today : yesterday);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DatedDownloadList<DateTime>(
            items: items,
            dateOf: (date) => date,
            itemBuilder: (_, index) {
              builds++;
              return SizedBox(height: 180, child: Text('item $index'));
            },
          ),
        ),
      ),
    );
    expect(find.text('Hari ini'), findsOneWidget);
    expect(find.byType(SliverStickyHeader), findsNWidgets(2));
    expect(builds, lessThan(15));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -550));
    await tester.pumpAndSettle();
    expect(find.text('Kemarin'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
