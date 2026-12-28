import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/screens/subscriptions_screen.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:anime_viewer/widgets/anime_video_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = StorageService();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await storage.init();
  });

  test(
    'undo sebagian seri mempertahankan episode lain dan provider lain',
    () async {
      await storage.clearHistory();
      WatchHistoryItem entry(String id, String provider, double progress) =>
          WatchHistoryItem(
            animeId: 'series',
            episodeId: id,
            animeTitle: 'Series',
            episodeTitle: id,
            poster: '',
            watchedTimestamp: 10,
            progress: progress,
            provider: provider,
          );
      await storage.saveHistory(entry('one', 'otakudesu', 1));
      await storage.saveHistory(entry('two', 'otakudesu', 0.8));
      await storage.saveHistory(entry('one', 'samehadaku', 0.6));
      await storage.restoreSeriesHistory(
        'otakudesu',
        'series',
        [entry('one', 'otakudesu', 0.2)],
        episodeIds: {'one'},
      );
      expect(storage.getHistory(), hasLength(3));
      expect(
        storage.getHistory().firstWhere((e) => e.episodeId == 'two').progress,
        0.8,
      );
      expect(
        storage
            .getHistory()
            .firstWhere((e) => e.provider == 'samehadaku')
            .progress,
        0.6,
      );
    },
  );

  testWidgets(
    'folder mandiri dapat dicari dan swipe tidak menambahkan subscription',
    (tester) async {
      final item = AnimeItem(
        title: 'Langit Biru',
        poster: '',
        animeId: 'sky',
        provider: 'otakudesu',
      );
      await storage.createCollectionFolder('Akhir pekan');
      await storage.toggleItemInCollectionFolder('Akhir pekan', item);
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SubscriptionsScreen())),
      );
      await tester.tap(find.text('Akhir pekan (1)'));
      await tester.pumpAndSettle();
      expect(find.byType(AnimeVideoCard), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'tidak cocok');
      await tester.pumpAndSettle();
      expect(find.byType(AnimeVideoCard), findsNothing);
      await tester.enterText(find.byType(TextField), 'langit');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(Dismissible));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Dismissible), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(storage.getCollectionFolders()['Akhir pekan'], isEmpty);
      expect(storage.isSubscribed('sky'), isFalse);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Urungkan'));
      await tester.pumpAndSettle();
      expect(storage.getCollectionFolders()['Akhir pekan'], hasLength(1));
      expect(storage.isSubscribed('sky'), isFalse);
    },
  );
}
