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
      await storage.togglePlaybackQueue(
        AnimeItem(
          title: anime.title,
          poster: anime.poster,
          animeId: anime.animeId,
          directEpisodeId: 'episode-antrean',
          provider: 'samehadaku',
        ),
      );
      await storage.savePlaybackBookmark(
        const PlaybackBookmark(
          id: 'bookmark-uji',
          provider: 'samehadaku',
          animeId: 'anime-uji',
          episodeId: 'episode-uji',
          animeTitle: 'Anime Uji',
          episodeTitle: 'Episode 1',
          poster: 'poster.jpg',
          positionSeconds: 321,
          note: 'Adegan favorit',
          createdAt: 123456,
        ),
      );
      await storage.setHomeSectionOrder(const [
        'feed',
        'continue',
        'spotlight',
      ]);
      await storage.setHighContrastEnabled(true);

      final backup = await storage.exportBackup();

      await storage.toggleSubscription(anime);
      await storage.toggleWatchLater(anime);
      await storage.clearHistory();
      await storage.clearSearchHistory();
      await storage.clearPlaybackQueue();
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
      expect(
        storage.getPlaybackQueue().single.directEpisodeId,
        'episode-antrean',
      );
      expect(storage.getPlaybackBookmarks().single.positionSeconds, 321);
      expect(storage.getHomeSectionOrder().first, 'feed');
      expect(storage.getHighContrastEnabled(), isTrue);
    },
  );

  test('antrean episode menjaga identitas provider dan urutan lokal', () async {
    final storage = StorageService();
    await storage.clearPlaybackQueue();
    final first = AnimeItem(
      title: 'Seri Pertama',
      poster: 'first.jpg',
      animeId: 'seri-sama',
      directEpisodeId: 'episode-1',
      provider: 'otakudesu',
    );
    final second = AnimeItem(
      title: 'Seri Kedua',
      poster: 'second.jpg',
      animeId: 'seri-sama',
      directEpisodeId: 'episode-1',
      provider: 'samehadaku',
    );

    await storage.togglePlaybackQueue(first);
    await storage.togglePlaybackQueue(second);
    expect(storage.getPlaybackQueue(), hasLength(2));

    await storage.movePlaybackQueueItem(1, 0);
    expect(storage.getPlaybackQueue().first.provider, 'samehadaku');

    await storage.removeFromPlaybackQueue('episode-1', provider: 'otakudesu');
    expect(storage.getPlaybackQueue().single.provider, 'samehadaku');
    await storage.clearPlaybackQueue();
  });

  test(
    'episode dapat ditandai selesai dan dikembalikan ke belum ditonton',
    () async {
      final storage = StorageService();
      await storage.markEpisodeWatched(
        animeId: 'seri-manual',
        episodeId: 'episode-manual',
        animeTitle: 'Seri Manual',
        episodeTitle: 'Episode Manual',
        poster: '',
        provider: 'donghua',
        watched: true,
      );
      final completed = storage.getHistory().firstWhere(
        (item) => item.episodeId == 'episode-manual',
      );
      expect(completed.isCompleted, isTrue);

      await storage.markEpisodeWatched(
        animeId: 'seri-manual',
        episodeId: 'episode-manual',
        animeTitle: 'Seri Manual',
        episodeTitle: 'Episode Manual',
        poster: '',
        provider: 'donghua',
        watched: false,
      );
      expect(
        storage.getHistory().where(
          (item) => item.episodeId == 'episode-manual',
        ),
        isEmpty,
      );
    },
  );

  test('status episode massal tetap lokal dan provider-aware', () async {
    final storage = StorageService();
    final episodes = [
      EpisodeItem(
        title: 'Episode Bulk 1',
        episodeId: 'bulk-episode-1',
        provider: 'samehadaku',
      ),
      EpisodeItem(
        title: 'Episode Bulk 2',
        episodeId: 'bulk-episode-2',
        provider: 'samehadaku',
      ),
    ];

    await storage.markEpisodesWatchedBulk(
      animeId: 'seri-bulk',
      animeTitle: 'Seri Bulk',
      poster: '',
      provider: 'samehadaku',
      episodes: episodes,
      watched: true,
    );
    final completed = storage.getHistory().where(
      (item) => item.animeId == 'seri-bulk' && item.provider == 'samehadaku',
    );
    expect(completed, hasLength(2));
    expect(completed.every((item) => item.isCompleted), isTrue);

    await storage.markEpisodesWatchedBulk(
      animeId: 'seri-bulk',
      animeTitle: 'Seri Bulk',
      poster: '',
      provider: 'samehadaku',
      episodes: episodes,
      watched: false,
    );
    expect(
      storage.getHistory().where(
        (item) => item.animeId == 'seri-bulk' && item.provider == 'samehadaku',
      ),
      isEmpty,
    );
  });

  test('restore menolak JSON yang bukan backup AnimeTube', () async {
    final storage = StorageService();
    expect(
      () => storage.importBackup('{"format":"aplikasi-lain"}'),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'error validasi download tersimpan lokal dan dapat dibersihkan',
    () async {
      final storage = StorageService();
      await storage.saveDownloadValidationError(
        'task-html',
        'Server mengirim halaman web.',
      );

      expect(
        storage.getDownloadValidationError('task-html'),
        'Server mengirim halaman web.',
      );

      await storage.removeDownloadValidationError('task-html');
      expect(storage.getDownloadValidationError('task-html'), isNull);
    },
  );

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

  test(
    'preferensi player dan pencarian koleksi tetap sepenuhnya lokal',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      await storage.init();

      final anime = AnimeItem(
        title: 'Judul Lokal Spesial',
        poster: 'poster.jpg',
        animeId: 'lokal-1',
        provider: 'donghua',
      );
      await storage.toggleWatchLater(anime);
      await storage.setAutoplayNext(true);
      await storage.savePreferredServer('donghua', 'Server Cepat');
      await storage.recordProviderRequest('donghua', success: true);
      await storage.recordProviderRequest(
        'donghua',
        success: false,
        error: 'Timeout aman',
      );

      expect(storage.searchLocalAnime('lokal').single.animeId, 'lokal-1');
      expect(storage.getAutoplayNext(), isTrue);
      expect(storage.getPreferredServer('donghua'), 'Server Cepat');
      expect(storage.getProviderHealth()['donghua']?['successes'], 1);
      expect(storage.getProviderHealth()['donghua']?['failures'], 1);
      expect(
        storage.getProviderHealth()['donghua']?['lastError'],
        'Timeout aman',
      );

      await storage.clearWatchLater();
    },
  );

  test('path download publik tersimpan lokal dan dapat dihapus', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.init();

    await storage.saveDownloadPublicPath(
      'task-download-1',
      'content://downloads/AnimeTube/video.mp4',
    );
    expect(
      storage.getDownloadPublicPath('task-download-1'),
      'content://downloads/AnimeTube/video.mp4',
    );

    await storage.removeDownloadPublicPath('task-download-1');
    expect(storage.getDownloadPublicPath('task-download-1'), isNull);
  });

  test('state navigasi dan preferensi PiP tersimpan lokal', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.init();

    await storage.setMainTabIndex(2);
    await storage.setExploreTabIndex('nekopoi', 1);
    await storage.saveHomePageState(
      'nekopoi',
      category: 'Terbaru',
      scrollOffset: 840.5,
      visibleItemCount: 30,
    );
    await storage.setPictureInPictureEnabled(true);

    expect(storage.getMainTabIndex(), 2);
    expect(storage.getExploreTabIndex('nekopoi'), 1);
    expect(storage.getHomePageState('nekopoi')['category'], 'Terbaru');
    expect(storage.getHomePageState('nekopoi')['scrollOffset'], 840.5);
    expect(storage.getHomePageState('nekopoi')['visibleItemCount'], 30);
    expect(storage.getPictureInPictureEnabled(), isTrue);

    await storage.setMainTabIndex(0);
    await storage.setPictureInPictureEnabled(false);
  });

  test(
    'QoL player, folder koleksi, dan detail offline tersimpan lokal',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      await storage.init();

      final anime = AnimeItem(
        title: 'Seri Offline',
        poster: 'poster.jpg',
        animeId: 'seri-offline',
        provider: 'samehadaku',
      );
      await storage.createCollectionFolder('Favorit Aksi');
      await storage.toggleItemInCollectionFolder('Favorit Aksi', anime);
      await storage.savePlaybackMarkers(
        anime.provider,
        anime.animeId,
        introEnd: 90,
        outroStart: 1280,
      );
      await storage.setWifiOnlyDownloads(true);
      await storage.setDownloadRetries(4);
      await storage.setPreferredQuality('720p');
      await storage.setTextScale(1.2);
      await storage.setPrivacyShieldEnabled(true);
      await storage.setNextEpisodeCountdown(8);
      await storage.setDataSaverEnabled(true);
      await storage.setDownloadConcurrency(1);
      await storage.setMinimumFreeSpaceMb(1024);
      await storage.setAutoDeleteWatchedDownloads(true);
      await storage.setMediaNotificationEnabled(true);
      await storage.setSessionRestoreEnabled(true);
      await storage.saveLastContentRoute({
        'type': 'detail',
        'animeId': anime.animeId,
        'title': anime.title,
        'poster': anime.poster,
        'provider': anime.provider,
      });
      await storage.saveDetailSnapshot(
        AnimeDetail(
          title: anime.title,
          poster: anime.poster,
          genres: const ['Action', 'Fantasy'],
          synopsis: 'Detail tetap tersedia tanpa request baru.',
          episodeList: [
            EpisodeItem(
              title: 'Episode 1',
              eps: 1,
              episodeId: 'episode-1',
              animeId: anime.animeId,
              provider: anime.provider,
            ),
          ],
          recommendedAnimeList: const [],
          animeId: anime.animeId,
          provider: anime.provider,
        ),
      );

      expect(storage.getCollectionFolders()['Favorit Aksi'], hasLength(1));
      expect(storage.getPlaybackMarkers(anime.provider, anime.animeId), {
        'introEnd': 90,
        'recapStart': null,
        'recapEnd': null,
        'outroStart': 1280,
      });
      expect(storage.getWifiOnlyDownloads(), isTrue);
      expect(storage.getDownloadRetries(), 4);
      expect(storage.getPreferredQuality(), '720p');
      expect(storage.getTextScale(), 1.2);
      expect(storage.getPrivacyShieldEnabled(), isTrue);
      expect(storage.getNextEpisodeCountdown(), 8);
      expect(
        storage.getStorageSchemaVersion(),
        StorageService.currentSchemaVersion,
      );
      expect(storage.getDataSaverEnabled(), isTrue);
      expect(storage.getDownloadConcurrency(), 1);
      expect(storage.getMinimumFreeSpaceMb(), 1024);
      expect(storage.getAutoDeleteWatchedDownloads(), isTrue);
      expect(storage.getMediaNotificationEnabled(), isTrue);
      expect(storage.getLastContentRoute()?['animeId'], anime.animeId);
      expect(
        storage
            .getDetailSnapshot(anime.provider, anime.animeId)
            ?.episodeList
            .single
            .episodeId,
        'episode-1',
      );

      final backup = await storage.exportBackup();
      await storage.setDataSaverEnabled(false);
      await storage.setDownloadConcurrency(3);
      await storage.setMinimumFreeSpaceMb(256);
      await storage.setAutoDeleteWatchedDownloads(false);
      await storage.importBackup(backup);
      expect(storage.getDataSaverEnabled(), isTrue);
      expect(storage.getDownloadConcurrency(), 1);
      expect(storage.getMinimumFreeSpaceMb(), 1024);
      expect(storage.getAutoDeleteWatchedDownloads(), isTrue);

      await storage.clearLastContentRoute();
    },
  );
}
