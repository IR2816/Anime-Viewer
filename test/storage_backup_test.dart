import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'backup dan restore mempertahankan provider serta progress lokal',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      await storage.init();

      final anime = AnimeItem(
        title: 'Anime Uji',
        poster: 'https://example.com/anime.jpg',
        animeId: 'anime-uji',
        provider: 'samehadaku',
      );
      await storage.toggleSubscription(anime);
      await storage.toggleWatchLater(anime);
      await storage.toggleLike('episode-uji', provider: 'samehadaku');
      await storage.saveHistory(
        WatchHistoryItem(
          animeId: anime.animeId,
          episodeId: 'episode-uji',
          animeTitle: anime.title,
          episodeTitle: 'Episode 1',
          poster: anime.poster,
          watchedTimestamp: 123456,
          progress: 0.5,
          watchedDurationSeconds: 600,
          totalDurationSeconds: 1200,
          provider: 'samehadaku',
        ),
      );
      await storage.addSearchQuery('Anime Uji');
      await storage.setSelectedProvider('animekompi');

      final backup = await storage.exportBackup();

      await storage.toggleSubscription(anime);
      await storage.toggleWatchLater(anime);
      await storage.clearHistory();
      await storage.clearSearchHistory();
      await storage.setSelectedProvider('otakudesu');

      final result = await storage.importBackup(backup);

      expect(result.subscriptions, 1);
      expect(result.watchLater, 1);
      expect(result.history, 1);
      expect(storage.getSubscriptions().single.provider, 'samehadaku');
      expect(storage.getWatchLater().single.provider, 'samehadaku');
      expect(storage.getHistory().single.progress, 0.5);
      expect(storage.isLiked('episode-uji', provider: 'samehadaku'), isTrue);
      expect(storage.getSelectedProvider(), 'animekompi');
      expect(storage.getSearchHistory(), ['Anime Uji']);
    },
  );

  test('restore menolak JSON yang bukan backup AnimeTube', () async {
    final storage = StorageService();
    expect(
      () => storage.importBackup('{"format":"aplikasi-lain"}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('riwayat pencarian dapat dihapus per item tanpa peka huruf', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.init();
    await storage.clearSearchHistory();

    await storage.addSearchQuery('One Piece');
    await storage.addSearchQuery('Naruto');
    await storage.removeSearchQuery('ONE PIECE');

    expect(storage.getSearchHistory(), ['Naruto']);
  });
}
