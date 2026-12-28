import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anime_viewer/widgets/player_frame.dart';

void main() {
  testWidgets('Toolbar outside video, fullscreen accessible, lock reversible', (
    tester,
  ) async {
    var locked = false;
    var fullscreenTaps = 0;
    var serverTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 320,
              child: PlayerFrame(
                serverName: 'Server dengan nama panjang sekali',
                locked: locked,
                blockedPopups: 3,
                onSelectServer: () => serverTaps++,
                onToggleLock: () => setState(() => locked = !locked),
                child: Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    tooltip: 'Fullscreen provider',
                    onPressed: () => fullscreenTaps++,
                    icon: const Icon(Icons.fullscreen),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final viewport = tester.getRect(
      find.byKey(const ValueKey('player-viewport')),
    );
    final toolbar = tester.getRect(
      find.byKey(const ValueKey('player-toolbar')),
    );
    expect(toolbar.top, greaterThanOrEqualTo(viewport.bottom));
    expect(viewport.width / viewport.height, closeTo(16 / 9, 0.01));
    await tester.tap(find.byTooltip('Fullscreen provider'));
    await tester.tap(find.byType(TextButton));
    expect(fullscreenTaps, 1);
    expect(serverTaps, 1);
    await tester.tap(find.byTooltip('Kunci sentuhan player'));
    await tester.pump();
    expect(
      tester
          .widget<AbsorbPointer>(
            find.descendant(
              of: find.byType(PlayerFrame),
              matching: find.byType(AbsorbPointer),
            ),
          )
          .absorbing,
      isTrue,
    );
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Buka kunci kontrol'));
    await tester.pump();
    await tester.tap(find.byTooltip('Fullscreen provider'));
    expect(fullscreenTaps, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Long labels and large text fit narrow toolbar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SizedBox(
              width: 280,
              child: PlayerFrame(
                serverName: 'Nama server streaming yang sangat panjang',
                locked: false,
                blockedPopups: 10,
                onSelectServer: () {},
                onToggleLock: () {},
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
