import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../models/collection_status.dart';
import 'local_database/snapshot_database.dart';
import 'local_database/snapshot_connection.dart';

class BackupImportResult {
  final int subscriptions;
  final int history;
  final int watchLater;
  final int liked;
  final int searchHistory;

  const BackupImportResult({
    required this.subscriptions,
    required this.history,
    required this.watchLater,
    required this.liked,
    required this.searchHistory,
  });
}

class StorageService extends ChangeNotifier {
  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  late SharedPreferences _prefs;
  bool _isInitialized = false;
  SnapshotDatabase? _snapshotDatabase;
  Map<String, dynamic>? _snapshotCache;
  Future<void>? _snapshotWrites;
  bool snapshotDatabaseUnavailable = false;
  bool get usesSnapshotDatabase => _snapshotDatabase != null;

  Future<void> _queueSnapshotWrite(Future<void> Function() action) async {
    final previous = _snapshotWrites;
    final done = Completer<void>();
    _snapshotWrites = done.future;
    try {
      if (previous != null) await previous;
      await action();
    } finally {
      if (identical(_snapshotWrites, done.future)) _snapshotWrites = null;
      done.complete();
    }
  }

  /// Called once at startup; Web keeps the existing local preferences path.
  Future<void> initializeSnapshotDatabase() async {
    if (_snapshotDatabase != null) return;
    SnapshotDatabase? candidate;
    try {
      final connection = await openSnapshotConnection();
      if (connection == null) return;
      candidate = SnapshotDatabase(connection);
      await candidate.importLegacyOnce(_readSnapshots());
      _snapshotCache = await candidate.readSnapshots();
      _snapshotDatabase = candidate;
      snapshotDatabaseUnavailable = false;
    } catch (_) {
      await candidate?.close();
      snapshotDatabaseUnavailable = true;
      // Preserve legacy cache if SQLite cannot be opened; never erase user data.
    }
  }

  Map<String, dynamic> _readSnapshots() {
    if (_snapshotCache != null) return Map.of(_snapshotCache!);
    try {
      final raw = json.decode(_prefs.getString(_keyDetailSnapshots) ?? '{}');
      return raw is Map<String, dynamic> ? raw : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeSnapshots(Map<String, dynamic> values) async {
    final database = _snapshotDatabase;
    if (database == null) {
      await _prefs.setString(_keyDetailSnapshots, json.encode(values));
    } else {
      await database.replaceSnapshots(values);
      _snapshotCache = Map.of(values);
    }
  }

  static const String _keySubscriptions = 'yt_subscriptions';
  static const _keySeriesStatuses = 'yt_series_statuses';
  static const _keyBackupBaseline = 'yt_backup_baseline';
  static const _keyBackupSnooze = 'yt_backup_snooze';

  Map<String, String> _validatedStatuses(Object? raw) {
    if (raw is! Map) return {};
    return Map.fromEntries(
      raw.entries
          .where((entry) {
            final parts = entry.key.toString().split('::');
            return parts.length == 2 &&
                parts.last.isNotEmpty &&
                AnimeProviders.isSelectable(parts.first) &&
                CollectionStatus.values.any(
                  (value) => value.name == entry.value,
                );
          })
          .take(2000)
          .map(
            (entry) => MapEntry(entry.key.toString(), entry.value.toString()),
          ),
    );
  }

  Map<String, String> getSeriesStatuses() {
    if (!_isInitialized) return {};
    try {
      return _validatedStatuses(
        json.decode(_prefs.getString(_keySeriesStatuses) ?? '{}'),
      );
    } catch (_) {
      return {};
    }
  }

  CollectionStatus? getSeriesStatus(String provider, String id) {
    final value = getSeriesStatuses()['$provider::$id'];
    for (final status in CollectionStatus.values) {
      if (status.name == value) return status;
    }
    return null;
  }

  Future<void> setSeriesStatus(
    String provider,
    String id,
    CollectionStatus? status,
  ) async {
    if (!_isInitialized) await init();
    if (!AnimeProviders.isSelectable(provider) ||
        id.isEmpty ||
        id.contains('::')) {
      return;
    }
    final values = getSeriesStatuses();
    final key = '$provider::$id';
    if (status == null) {
      values.remove(key);
    } else {
      values[key] = status.name;
    }
    await _prefs.setString(
      _keySeriesStatuses,
      json.encode(_validatedStatuses(values)),
    );
    notifyListeners();
  }

  List<String> backupCollectionFingerprint() {
    final states = getSeriesStatuses();
    return {
      ...getSubscriptions().map((e) => 'ikuti:${e.provider}::${e.animeId}'),
      ...getWatchLater().map((e) => 'nanti:${e.provider}::${e.animeId}'),
      ...states.entries.map((e) => 'status:${e.key}:${e.value}'),
    }.toList()..sort();
  }

  bool get shouldRemindBackup {
    if (!_isInitialized) return false;
    if (DateTime.now().millisecondsSinceEpoch <
        (_prefs.getInt(_keyBackupSnooze) ?? 0)) {
      return false;
    }
    final before = (_prefs.getStringList(_keyBackupBaseline) ?? []).toSet();
    final now = backupCollectionFingerprint().toSet();
    return now.difference(before).length + before.difference(now).length >= 10;
  }

  Future<void> markBackupSaved(List<String> fingerprint) async {
    if (!_isInitialized) await init();
    await _prefs.setStringList(_keyBackupBaseline, fingerprint);
    notifyListeners();
  }

  Future<void> snoozeBackupReminder() async {
    if (!_isInitialized) await init();
    await _prefs.setInt(
      _keyBackupSnooze,
      DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch,
    );
    notifyListeners();
  }

  List<AnimeDetail> getDetailSnapshots() {
    if (!_isInitialized) return [];
    try {
      final raw = _readSnapshots();
      return raw.keys
          .map((key) {
            final parts = key.toString().split('::');
            return parts.length == 2
                ? getDetailSnapshot(parts.first, parts.last)
                : null;
          })
          .whereType<AnimeDetail>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  int get snapshotBytes =>
      !_isInitialized ? 0 : utf8.encode(json.encode(_readSnapshots())).length;

  Future<void> clearDetailSnapshots() async {
    if (!_isInitialized) await init();
    await _queueSnapshotWrite(() async {
      await _writeSnapshots({});
      await _prefs.remove(_keyDetailSnapshots);
    });
    notifyListeners();
  }

  static const String _keyHistory = 'yt_watch_history';
  static const String _keyWatchLater = 'yt_watch_later';
  static const String _keyLiked = 'yt_liked_items';
  static const String _keyLikedMetadata = 'yt_liked_metadata';
  static const String _keyProvider = 'yt_selected_provider';
  static const String _keyAdultContentAcknowledged =
      'yt_adult_content_acknowledged';
  static const String _keySearchHistory = 'yt_search_history';
  static const String _keyRateLimitNoticeAcknowledged =
      'yt_rate_limit_notice_acknowledged';
  static const String _keyApiRequestTimestamps = 'yt_api_request_timestamps';
  static const String _keyPreferredServers = 'yt_preferred_servers';
  static const String _keyAutoplayNext = 'yt_autoplay_next';
  static const String _keyMediaKit = 'yt_media_kit_enabled';

  bool getMediaKitEnabled() =>
      _isInitialized && (_prefs.getBool(_keyMediaKit) ?? false);

  Future<void> setMediaKitEnabled(bool enabled) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyMediaKit, enabled);
    notifyListeners();
  }

  static const String _keyPlaybackQueue = 'yt_playback_queue';
  static const String _keyProviderHealth = 'yt_provider_health';
  static const String _keyDownloadPublicPaths = 'yt_download_public_paths';
  static const String _keyDownloadValidationErrors =
      'yt_download_validation_errors';
  static const String _keyMainTabIndex = 'yt_main_tab_index';
  static const String _keyHomePageStates = 'yt_home_page_states';
  static const String _keyExploreTabIndexes = 'yt_explore_tab_indexes';
  static const String _keyPictureInPicture = 'yt_picture_in_picture';
  static const String _keyWifiOnlyDownloads = 'yt_wifi_only_downloads';
  static const String _keyDownloadRetries = 'yt_download_retries';
  static const String _keyPreferredQuality = 'yt_preferred_quality';
  static const String _keyTextScale = 'yt_text_scale';
  static const String _keyPrivacyShield = 'yt_privacy_shield';
  static const String _keyNextEpisodeCountdown = 'yt_next_episode_countdown';
  static const String _keyPlaybackMarkers = 'yt_playback_markers';
  static const String _keyCollectionFolders = 'yt_collection_folders';
  static const String _keyDetailSnapshots = 'yt_detail_snapshots';
  static const String _keySchemaVersion = 'yt_storage_schema_version';
  static const String _keyDataSaver = 'yt_data_saver';
  static const String _keyDownloadConcurrency = 'yt_download_concurrency';
  static const String _keyMinimumFreeSpaceMb = 'yt_minimum_free_space_mb';
  static const String _keyAutoDeleteWatchedDownloads =
      'yt_auto_delete_watched_downloads';
  static const String _keySessionRestoreEnabled = 'yt_session_restore_enabled';
  static const String _keyLastContentRoute = 'yt_last_content_route';
  static const String _keyMediaNotification = 'yt_media_notification';
  static const String _keyPlaybackBookmarks = 'yt_playback_bookmarks';
  static const String _keyNewEpisodeCounts = 'yt_new_episode_counts';
  static const String _keyHomeSectionOrder = 'yt_home_section_order';
  static const String _keyHighContrast = 'yt_high_contrast';
  static const String _keyReduceMotion = 'yt_reduce_motion';
  static const String _keyLargeTouchTargets = 'yt_large_touch_targets';
  static const String _keySubtitleScale = 'yt_subtitle_scale';
  static const String _keySubtitleDelayMs = 'yt_subtitle_delay_ms';
  static const String _keySubtitleBackground = 'yt_subtitle_background';

  static const int currentSchemaVersion = 3;

  static const String backupFormat = 'animetube-local-backup';
  static const int backupVersion = 1;

  void _safeNotifyListeners() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      notifyListeners();
    });
  }

  Future<void> init() async {
    if (_isInitialized) return;
    _prefs = await SharedPreferences.getInstance();
    await _runMigrations();
    _isInitialized = true;
    _safeNotifyListeners();
  }

  Future<void> _runMigrations() async {
    var version = _prefs.getInt(_keySchemaVersion) ?? 0;
    if (version < 1) {
      final provider = _prefs.getString(_keyProvider);
      if (provider == null || !AnimeProviders.isSelectable(provider)) {
        await _prefs.setString(_keyProvider, AnimeProviders.fallbackId);
      }
      version = 1;
    }
    if (version < 2) {
      const allowedQualities = {'auto', '360p', '480p', '720p', '1080p'};
      final quality = _prefs.getString(_keyPreferredQuality);
      if (quality != null && !allowedQualities.contains(quality)) {
        await _prefs.setString(_keyPreferredQuality, 'auto');
      }
      await _prefs.setInt(
        _keyDownloadConcurrency,
        (_prefs.getInt(_keyDownloadConcurrency) ?? 2).clamp(1, 3),
      );
      await _prefs.setInt(
        _keyMinimumFreeSpaceMb,
        (_prefs.getInt(_keyMinimumFreeSpaceMb) ?? 512).clamp(128, 4096),
      );
      version = 2;
    }
    if (version < 3) {
      await _prefs.setStringList(
        _keyHomeSectionOrder,
        _normalizeHomeSections(_prefs.getStringList(_keyHomeSectionOrder)),
      );
      version = 3;
    }
    await _prefs.setInt(_keySchemaVersion, currentSchemaVersion);
  }

  int getStorageSchemaVersion() =>
      _isInitialized ? _prefs.getInt(_keySchemaVersion) ?? 0 : 0;

  // ==========================================
  // SUBSCRIPTIONS / BOOKMARKS (KOLEKSI)
  // ==========================================

  List<AnimeItem> getSubscriptions() {
    if (!_isInitialized) return [];
    final raw = _prefs.getStringList(_keySubscriptions) ?? [];
    return raw
        .map((str) {
          try {
            return AnimeItem.fromJson(json.decode(str));
          } catch (e) {
            return null;
          }
        })
        .whereType<AnimeItem>()
        .toList();
  }

  /// Checks an item by both its source and ID. IDs are not globally unique
  /// because each provider owns its own catalogue.
  bool isSubscribed(String animeId, {String provider = 'otakudesu'}) {
    if (animeId.isEmpty || !_isInitialized) return false;
    final subs = getSubscriptions();
    return subs.any(
      (item) => item.animeId == animeId && item.provider == provider,
    );
  }

  Future<bool> toggleSubscription(AnimeItem item) async {
    if (!_isInitialized) await init();
    List<AnimeItem> current = getSubscriptions();
    final index = current.indexWhere(
      (i) => i.animeId == item.animeId && i.provider == item.provider,
    );
    bool subscribed;

    if (index >= 0) {
      current.removeAt(index);
      subscribed = false;
    } else {
      current.insert(0, item);
      subscribed = true;
    }

    final rawList = current.map((i) => json.encode(i.toJson())).toList();
    await _prefs.setStringList(_keySubscriptions, rawList);
    notifyListeners();
    return subscribed;
  }

  // ==========================================
  // WATCH HISTORY
  // ==========================================

  List<WatchHistoryItem> getHistory() {
    if (!_isInitialized) return [];
    final raw = _prefs.getStringList(_keyHistory) ?? [];
    return raw
        .map((str) {
          try {
            return WatchHistoryItem.fromJson(json.decode(str));
          } catch (e) {
            return null;
          }
        })
        .whereType<WatchHistoryItem>()
        .toList();
  }

  Future<void> saveHistory(WatchHistoryItem item) async {
    if (!_isInitialized) await init();
    List<WatchHistoryItem> history = getHistory();
    // Remove if already exists to push to front
    history.removeWhere(
      (i) => i.episodeId == item.episodeId && i.provider == item.provider,
    );
    history.insert(0, item);

    // Limit to 50 items
    if (history.length > 50) {
      history = history.sublist(0, 50);
    }

    final rawList = history.map((i) => json.encode(i.toJson())).toList();
    await _prefs.setStringList(_keyHistory, rawList);
    notifyListeners();
  }

  Future<void> clearHistory() async {
    if (!_isInitialized) await init();
    await _prefs.remove(_keyHistory);
    notifyListeners();
  }

  Future<void> removeFromHistory(
    String episodeId, {
    String provider = 'otakudesu',
  }) async {
    if (!_isInitialized) await init();
    List<WatchHistoryItem> history = getHistory();
    history.removeWhere(
      (i) => i.episodeId == episodeId && i.provider == provider,
    );
    final rawList = history.map((i) => json.encode(i.toJson())).toList();
    await _prefs.setStringList(_keyHistory, rawList);
    notifyListeners();
  }

  Future<void> restoreSeriesHistory(
    String provider,
    String animeId,
    List<WatchHistoryItem> previous, {
    Set<String>? episodeIds,
  }) async {
    if (!_isInitialized) await init();
    final history = getHistory()
      ..removeWhere(
        (item) =>
            item.provider == provider &&
            item.animeId == animeId &&
            (episodeIds == null || episodeIds.contains(item.episodeId)),
      )
      ..insertAll(0, previous);
    await _prefs.setStringList(
      _keyHistory,
      history.take(50).map((item) => json.encode(item.toJson())).toList(),
    );
    notifyListeners();
  }

  // ==========================================
  // WATCH LATER (TONTON NANTI)
  // ==========================================

  List<AnimeItem> getWatchLater() {
    if (!_isInitialized) return [];
    final raw = _prefs.getStringList(_keyWatchLater) ?? [];
    return raw
        .map((str) {
          try {
            return AnimeItem.fromJson(json.decode(str));
          } catch (e) {
            return null;
          }
        })
        .whereType<AnimeItem>()
        .toList();
  }

  bool isInWatchLater(String animeId, {String provider = 'otakudesu'}) {
    if (animeId.isEmpty || !_isInitialized) return false;
    final list = getWatchLater();
    return list.any(
      (item) => item.animeId == animeId && item.provider == provider,
    );
  }

  Future<bool> toggleWatchLater(AnimeItem item) async {
    if (!_isInitialized) await init();
    List<AnimeItem> current = getWatchLater();
    final index = current.indexWhere(
      (i) => i.animeId == item.animeId && i.provider == item.provider,
    );
    bool added;

    if (index >= 0) {
      current.removeAt(index);
      added = false;
    } else {
      current.insert(0, item);
      added = true;
    }

    final rawList = current.map((i) => json.encode(i.toJson())).toList();
    await _prefs.setStringList(_keyWatchLater, rawList);
    notifyListeners();
    return added;
  }

  Future<void> clearWatchLater() async {
    if (!_isInitialized) await init();
    await _prefs.remove(_keyWatchLater);
    notifyListeners();
  }

  // ==========================================
  // LIKED ITEMS (DISUKAI)
  // ==========================================

  List<String> getLikedIds() {
    if (!_isInitialized) return [];
    return _prefs.getStringList(_keyLiked) ?? [];
  }

  String _likedKey(String id, String provider) => '$provider::$id';

  bool isLiked(String id, {String provider = 'otakudesu'}) {
    if (id.isEmpty || !_isInitialized) return false;
    final liked = getLikedIds();
    // Keep pre-update Otakudesu likes readable without changing user data.
    return liked.contains(_likedKey(id, provider)) ||
        (provider == 'otakudesu' && liked.contains(id));
  }

  List<AnimeItem> getLikedItems() {
    if (!_isInitialized) return [];
    final raw = _prefs.getStringList(_keyLikedMetadata) ?? [];
    return raw
        .map((value) {
          try {
            return AnimeItem.fromJson(json.decode(value));
          } catch (_) {
            return null;
          }
        })
        .whereType<AnimeItem>()
        .toList();
  }

  Future<bool> toggleLike(
    String id, {
    String provider = 'otakudesu',
    AnimeItem? item,
  }) async {
    if (!_isInitialized) await init();
    List<String> liked = getLikedIds();
    final key = _likedKey(id, provider);
    bool isNowLiked;
    if (isLiked(id, provider: provider)) {
      liked.remove(key);
      if (provider == 'otakudesu') liked.remove(id);
      isNowLiked = false;
    } else {
      liked.add(key);
      isNowLiked = true;
    }
    final metadata = getLikedItems()
      ..removeWhere(
        (entry) =>
            entry.provider == provider &&
            (entry.directEpisodeId ?? entry.animeId) == id,
      );
    if (isNowLiked && item != null) metadata.insert(0, item);
    await _prefs.setStringList(_keyLiked, liked);
    await _prefs.setStringList(
      _keyLikedMetadata,
      metadata.map((entry) => json.encode(entry.toJson())).toList(),
    );
    notifyListeners();
    return isNowLiked;
  }

  // ==========================================
  // PROVIDER SETTING
  // ==========================================

  String getSelectedProvider() {
    if (!_isInitialized) return AnimeProviders.fallbackId;
    final stored = _prefs.getString(_keyProvider);
    if (stored == null || !AnimeProviders.isSelectable(stored)) {
      return AnimeProviders.fallbackId;
    }
    final config = AnimeProviders.byId(stored);
    if (config.ageRestricted && !hasAcknowledgedAdultContent()) {
      return AnimeProviders.fallbackId;
    }
    return stored;
  }

  Future<void> setSelectedProvider(String provider) async {
    if (!_isInitialized) await init();
    if (!AnimeProviders.isSelectable(provider)) return;
    final config = AnimeProviders.byId(provider);
    if (config.ageRestricted && !hasAcknowledgedAdultContent()) return;
    await _prefs.setString(_keyProvider, provider);
    notifyListeners();
  }

  bool hasAcknowledgedAdultContent() {
    if (!_isInitialized) return false;
    return _prefs.getBool(_keyAdultContentAcknowledged) ?? false;
  }

  Future<void> acknowledgeAdultContent() async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyAdultContentAcknowledged, true);
    notifyListeners();
  }

  // ==========================================
  // API RATE-LIMIT NOTICE
  // ==========================================

  bool hasAcknowledgedRateLimitNotice() {
    if (!_isInitialized) return false;
    return _prefs.getBool(_keyRateLimitNoticeAcknowledged) ?? false;
  }

  Future<void> acknowledgeRateLimitNotice() async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyRateLimitNoticeAcknowledged, true);
    notifyListeners();
  }

  List<DateTime> getApiRequestTimestamps() {
    if (!_isInitialized) return [];
    final now = DateTime.now();
    return (_prefs.getStringList(_keyApiRequestTimestamps) ?? [])
        .map(DateTime.tryParse)
        .whereType<DateTime>()
        .where(
          (timestamp) => now.difference(timestamp) < const Duration(minutes: 1),
        )
        .toList()
      ..sort();
  }

  Future<void> saveApiRequestTimestamps(List<DateTime> timestamps) async {
    if (!_isInitialized) await init();
    final now = DateTime.now();
    final values = timestamps
        .where(
          (timestamp) => now.difference(timestamp) < const Duration(minutes: 1),
        )
        .map((timestamp) => timestamp.toIso8601String())
        .toList();
    await _prefs.setStringList(_keyApiRequestTimestamps, values);
  }

  DateTime? getApiServerCooldown() => _isInitialized
      ? DateTime.tryParse(_prefs.getString('yt_api_server_cooldown') ?? '')
      : null;

  Future<void> saveApiServerCooldown(DateTime? until) async {
    if (!_isInitialized) await init();
    if (until == null) {
      await _prefs.remove('yt_api_server_cooldown');
    } else {
      await _prefs.setString('yt_api_server_cooldown', until.toIso8601String());
    }
  }

  // ==========================================
  // PLAYER & LOCAL API DIAGNOSTICS
  // ==========================================

  bool getAutoplayNext() {
    if (!_isInitialized) return true;
    return _prefs.getBool(_keyAutoplayNext) ?? true;
  }

  Future<void> setAutoplayNext(bool enabled) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyAutoplayNext, enabled);
    notifyListeners();
  }

  int getMainTabIndex() {
    if (!_isInitialized) return 0;
    return (_prefs.getInt(_keyMainTabIndex) ?? 0).clamp(0, 3);
  }

  Future<void> setMainTabIndex(int index) async {
    if (!_isInitialized) await init();
    await _prefs.setInt(_keyMainTabIndex, index.clamp(0, 3));
  }

  Map<String, dynamic> getHomePageState(String provider) {
    if (!_isInitialized) return const {};
    try {
      final raw = _prefs.getString(_keyHomePageStates);
      if (raw == null) return const {};
      final states = json.decode(raw);
      if (states is! Map) return const {};
      final state = states[provider];
      return state is Map
          ? state.map((key, value) => MapEntry(key.toString(), value))
          : const {};
    } catch (_) {
      return const {};
    }
  }

  Future<void> saveHomePageState(
    String provider, {
    required String category,
    required double scrollOffset,
    required int visibleItemCount,
  }) async {
    if (!_isInitialized) await init();
    Map<String, dynamic> states = {};
    try {
      final raw = _prefs.getString(_keyHomePageStates);
      final decoded = raw == null ? null : json.decode(raw);
      if (decoded is Map) {
        states = decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {}
    states[provider] = {
      'category': category,
      'scrollOffset': scrollOffset.clamp(0, 1000000),
      'visibleItemCount': visibleItemCount.clamp(10, 200),
    };
    await _prefs.setString(_keyHomePageStates, json.encode(states));
  }

  int getExploreTabIndex(String provider) {
    if (!_isInitialized) return 0;
    try {
      final raw = _prefs.getString(_keyExploreTabIndexes);
      final values = raw == null ? null : json.decode(raw);
      if (values is Map && values[provider] is num) {
        return (values[provider] as num).toInt().clamp(0, 2);
      }
    } catch (_) {}
    return 0;
  }

  Future<void> setExploreTabIndex(String provider, int index) async {
    if (!_isInitialized) await init();
    Map<String, dynamic> values = {};
    try {
      final raw = _prefs.getString(_keyExploreTabIndexes);
      final decoded = raw == null ? null : json.decode(raw);
      if (decoded is Map) {
        values = decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {}
    values[provider] = index.clamp(0, 2);
    await _prefs.setString(_keyExploreTabIndexes, json.encode(values));
  }

  bool getPictureInPictureEnabled() {
    if (!_isInitialized) return false;
    return _prefs.getBool(_keyPictureInPicture) ?? false;
  }

  Future<void> setPictureInPictureEnabled(bool enabled) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyPictureInPicture, enabled);
    notifyListeners();
  }

  bool getWifiOnlyDownloads() =>
      _isInitialized && (_prefs.getBool(_keyWifiOnlyDownloads) ?? false);

  Future<void> setWifiOnlyDownloads(bool enabled) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyWifiOnlyDownloads, enabled);
    notifyListeners();
  }

  int getDownloadRetries() => _isInitialized
      ? (_prefs.getInt(_keyDownloadRetries) ?? 2).clamp(0, 5)
      : 2;

  Future<void> setDownloadRetries(int retries) async {
    if (!_isInitialized) await init();
    await _prefs.setInt(_keyDownloadRetries, retries.clamp(0, 5));
    notifyListeners();
  }

  String getPreferredQuality() => _isInitialized
      ? _prefs.getString(_keyPreferredQuality) ?? 'auto'
      : 'auto';

  Future<void> setPreferredQuality(String quality) async {
    if (!_isInitialized) await init();
    const allowed = {'auto', '360p', '480p', '720p', '1080p'};
    await _prefs.setString(
      _keyPreferredQuality,
      allowed.contains(quality) ? quality : 'auto',
    );
    notifyListeners();
  }

  double getTextScale() => _isInitialized
      ? (_prefs.getDouble(_keyTextScale) ?? 1.0).clamp(0.9, 1.3)
      : 1.0;

  Future<void> setTextScale(double scale) async {
    if (!_isInitialized) await init();
    await _prefs.setDouble(_keyTextScale, scale.clamp(0.9, 1.3));
    notifyListeners();
  }

  bool getPrivacyShieldEnabled() =>
      _isInitialized && (_prefs.getBool(_keyPrivacyShield) ?? false);

  Future<void> setPrivacyShieldEnabled(bool enabled) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyPrivacyShield, enabled);
    notifyListeners();
  }

  int getNextEpisodeCountdown() => _isInitialized
      ? (_prefs.getInt(_keyNextEpisodeCountdown) ?? 5).clamp(0, 15)
      : 5;

  Future<void> setNextEpisodeCountdown(int seconds) async {
    if (!_isInitialized) await init();
    await _prefs.setInt(_keyNextEpisodeCountdown, seconds.clamp(0, 15));
    notifyListeners();
  }

  bool getDataSaverEnabled() =>
      _isInitialized && (_prefs.getBool(_keyDataSaver) ?? false);

  Future<void> setDataSaverEnabled(bool enabled) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyDataSaver, enabled);
    notifyListeners();
  }

  int getDownloadConcurrency() => _isInitialized
      ? (_prefs.getInt(_keyDownloadConcurrency) ?? 2).clamp(1, 3)
      : 2;

  Future<void> setDownloadConcurrency(int value) async {
    if (!_isInitialized) await init();
    await _prefs.setInt(_keyDownloadConcurrency, value.clamp(1, 3));
    notifyListeners();
  }

  int getMinimumFreeSpaceMb() => _isInitialized
      ? (_prefs.getInt(_keyMinimumFreeSpaceMb) ?? 512).clamp(128, 4096)
      : 512;

  Future<void> setMinimumFreeSpaceMb(int value) async {
    if (!_isInitialized) await init();
    await _prefs.setInt(_keyMinimumFreeSpaceMb, value.clamp(128, 4096));
    notifyListeners();
  }

  bool getAutoDeleteWatchedDownloads() =>
      _isInitialized &&
      (_prefs.getBool(_keyAutoDeleteWatchedDownloads) ?? false);

  Future<void> setAutoDeleteWatchedDownloads(bool enabled) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyAutoDeleteWatchedDownloads, enabled);
    notifyListeners();
  }

  bool getSessionRestoreEnabled() =>
      !_isInitialized || (_prefs.getBool(_keySessionRestoreEnabled) ?? true);

  Future<void> setSessionRestoreEnabled(bool enabled) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keySessionRestoreEnabled, enabled);
    if (!enabled) await _prefs.remove(_keyLastContentRoute);
    notifyListeners();
  }

  Map<String, dynamic>? getLastContentRoute() {
    if (!_isInitialized || !getSessionRestoreEnabled()) return null;
    try {
      final decoded = json.decode(
        _prefs.getString(_keyLastContentRoute) ?? '{}',
      );
      if (decoded is! Map) return null;
      final result = Map<String, dynamic>.from(decoded);
      final savedAt = (result['savedAt'] as num?)?.toInt() ?? 0;
      const maxAge = Duration(days: 7);
      if (DateTime.now().millisecondsSinceEpoch - savedAt >
          maxAge.inMilliseconds) {
        return null;
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastContentRoute(Map<String, dynamic> route) async {
    if (!_isInitialized) await init();
    if (!getSessionRestoreEnabled()) return;
    final payload = <String, dynamic>{
      ...route,
      'savedAt': DateTime.now().millisecondsSinceEpoch,
    };
    await _prefs.setString(_keyLastContentRoute, json.encode(payload));
  }

  Future<void> clearLastContentRoute() async {
    if (!_isInitialized) await init();
    await _prefs.remove(_keyLastContentRoute);
    notifyListeners();
  }

  bool getMediaNotificationEnabled() =>
      _isInitialized && (_prefs.getBool(_keyMediaNotification) ?? false);

  Future<void> setMediaNotificationEnabled(bool enabled) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyMediaNotification, enabled);
    notifyListeners();
  }

  List<PlaybackBookmark> getPlaybackBookmarks({String? episodeId}) {
    if (!_isInitialized) return const [];
    final raw = _prefs.getStringList(_keyPlaybackBookmarks) ?? const [];
    return raw
        .map((value) {
          try {
            return PlaybackBookmark.fromJson(json.decode(value));
          } catch (_) {
            return null;
          }
        })
        .whereType<PlaybackBookmark>()
        .where((item) => episodeId == null || item.episodeId == episodeId)
        .toList();
  }

  Future<void> savePlaybackBookmark(PlaybackBookmark bookmark) async {
    if (!_isInitialized) await init();
    final items = getPlaybackBookmarks()
      ..removeWhere((item) => item.id == bookmark.id)
      ..insert(0, bookmark);
    await _prefs.setStringList(
      _keyPlaybackBookmarks,
      items.take(200).map((item) => json.encode(item.toJson())).toList(),
    );
    notifyListeners();
  }

  Future<void> removePlaybackBookmark(String id) async {
    if (!_isInitialized) await init();
    final items = getPlaybackBookmarks()..removeWhere((item) => item.id == id);
    await _prefs.setStringList(
      _keyPlaybackBookmarks,
      items.map((item) => json.encode(item.toJson())).toList(),
    );
    notifyListeners();
  }

  Map<String, int?> getPlaybackMarkers(String provider, String animeId) {
    if (!_isInitialized) return const {};
    try {
      final decoded = json.decode(
        _prefs.getString(_keyPlaybackMarkers) ?? '{}',
      );
      final value = decoded['$provider::$animeId'];
      if (value is! Map) return const {};
      return {
        'introEnd': (value['introEnd'] as num?)?.toInt(),
        'recapStart': (value['recapStart'] as num?)?.toInt(),
        'recapEnd': (value['recapEnd'] as num?)?.toInt(),
        'outroStart': (value['outroStart'] as num?)?.toInt(),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> savePlaybackMarkers(
    String provider,
    String animeId, {
    int? introEnd,
    int? recapStart,
    int? recapEnd,
    int? outroStart,
  }) async {
    if (!_isInitialized) await init();
    Map<String, dynamic> decoded = {};
    try {
      final value = json.decode(_prefs.getString(_keyPlaybackMarkers) ?? '{}');
      if (value is Map) {
        decoded = value.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {}
    final key = '$provider::$animeId';
    if (introEnd == null &&
        recapStart == null &&
        recapEnd == null &&
        outroStart == null) {
      decoded.remove(key);
    } else {
      decoded[key] = {
        'introEnd': introEnd?.clamp(0, 7200),
        'recapStart': recapStart?.clamp(0, 7200),
        'recapEnd': recapEnd?.clamp(0, 7200),
        'outroStart': outroStart?.clamp(0, 72000),
      };
    }
    await _prefs.setString(_keyPlaybackMarkers, json.encode(decoded));
    notifyListeners();
  }

  Map<String, List<AnimeItem>> getCollectionFolders() {
    if (!_isInitialized) return const {};
    try {
      final decoded = json.decode(
        _prefs.getString(_keyCollectionFolders) ?? '{}',
      );
      if (decoded is! Map) return const {};
      return decoded.map((name, rawItems) {
        final items = rawItems is List
            ? rawItems
                  .whereType<Map>()
                  .map(
                    (item) =>
                        AnimeItem.fromJson(Map<String, dynamic>.from(item)),
                  )
                  .where((item) => item.animeId.isNotEmpty)
                  .toList()
            : <AnimeItem>[];
        return MapEntry(name.toString(), items);
      });
    } catch (_) {
      return const {};
    }
  }

  Future<void> createCollectionFolder(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final folders = getCollectionFolders();
    folders.putIfAbsent(clean, () => []);
    await _saveCollectionFolders(folders);
  }

  Future<void> deleteCollectionFolder(String name) async {
    final folders = getCollectionFolders()..remove(name);
    await _saveCollectionFolders(folders);
  }

  Future<void> toggleItemInCollectionFolder(String name, AnimeItem item) async {
    final folders = getCollectionFolders();
    final items = folders.putIfAbsent(name, () => []);
    final index = items.indexWhere(
      (entry) =>
          entry.provider == item.provider && entry.animeId == item.animeId,
    );
    if (index >= 0) {
      items.removeAt(index);
    } else {
      items.insert(0, item);
    }
    await _saveCollectionFolders(folders);
  }

  Future<void> _saveCollectionFolders(
    Map<String, List<AnimeItem>> folders,
  ) async {
    if (!_isInitialized) await init();
    final encoded = folders.map(
      (name, items) =>
          MapEntry(name, items.take(200).map((item) => item.toJson()).toList()),
    );
    await _prefs.setString(_keyCollectionFolders, json.encode(encoded));
    notifyListeners();
  }

  AnimeDetail? getDetailSnapshot(String provider, String animeId) {
    if (!_isInitialized) return null;
    try {
      final decoded = _readSnapshots();
      final raw = decoded['$provider::$animeId'];
      if (raw is! Map) return null;
      final payload = Map<String, dynamic>.from(raw['data'] as Map);
      return AnimeDetail.fromJson(payload, animeId, provider: provider);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDetailSnapshot(AnimeDetail detail) async {
    if (!_isInitialized) await init();
    await _queueSnapshotWrite(() => _saveDetailSnapshot(detail));
  }

  Future<void> _saveDetailSnapshot(AnimeDetail detail) async {
    final decoded = _readSnapshots();
    final snapshotKey = '${detail.provider}::${detail.animeId}';
    final previousRaw = decoded[snapshotKey];
    final previousIds = <String>{};
    if (previousRaw is Map && previousRaw['data'] is Map) {
      final oldEpisodes = (previousRaw['data'] as Map)['episodeList'];
      if (oldEpisodes is List) {
        for (final episode in oldEpisodes.whereType<Map>()) {
          final id = episode['episodeId']?.toString();
          if (id != null && id.isNotEmpty) previousIds.add(id);
        }
      }
    }
    final payload = detail.toJson();
    if (payload['episodeList'] is List) {
      payload['episodeList'] = (payload['episodeList'] as List)
          .take(300)
          .toList();
    }
    if (payload['recommendedAnimeList'] is List) {
      payload['recommendedAnimeList'] =
          (payload['recommendedAnimeList'] as List).take(20).toList();
    }
    decoded[snapshotKey] = {
      'savedAt': DateTime.now().millisecondsSinceEpoch,
      'data': payload,
    };
    while (decoded.length > 30) {
      decoded.remove(decoded.keys.first);
    }
    await _writeSnapshots(decoded);
    if (previousIds.isNotEmpty &&
        (isSubscribed(detail.animeId, provider: detail.provider) ||
            isInWatchLater(detail.animeId, provider: detail.provider))) {
      final added = detail.episodeList
          .where((episode) => !previousIds.contains(episode.episodeId))
          .length;
      if (added > 0) {
        final counts = _newEpisodeCounts();
        counts[snapshotKey] = ((counts[snapshotKey] ?? 0) + added).clamp(
          0,
          999,
        );
        await _prefs.setString(_keyNewEpisodeCounts, json.encode(counts));
        _safeNotifyListeners();
      }
    }
  }

  Map<String, int> _newEpisodeCounts() {
    if (!_isInitialized) return {};
    try {
      final raw = json.decode(_prefs.getString(_keyNewEpisodeCounts) ?? '{}');
      if (raw is! Map) return {};
      return raw.map(
        (key, value) => MapEntry(key.toString(), (value as num?)?.toInt() ?? 0),
      );
    } catch (_) {
      return {};
    }
  }

  int getNewEpisodeCount(String provider, String animeId) =>
      _newEpisodeCounts()['$provider::$animeId'] ?? 0;

  Future<void> markEpisodesSeen(String provider, String animeId) async {
    if (!_isInitialized) await init();
    final counts = _newEpisodeCounts();
    if (counts.remove('$provider::$animeId') == null) return;
    await _prefs.setString(_keyNewEpisodeCounts, json.encode(counts));
    notifyListeners();
  }

  static List<String> _normalizeHomeSections(List<String>? input) {
    const allowed = ['continue', 'spotlight', 'feed'];
    final result = <String>[];
    for (final value in input ?? const <String>[]) {
      if (allowed.contains(value) && !result.contains(value)) result.add(value);
    }
    for (final value in allowed) {
      if (!result.contains(value)) result.add(value);
    }
    return result;
  }

  List<String> getHomeSectionOrder() => _normalizeHomeSections(
    _isInitialized ? _prefs.getStringList(_keyHomeSectionOrder) : null,
  );

  Future<void> setHomeSectionOrder(List<String> order) async {
    if (!_isInitialized) await init();
    await _prefs.setStringList(
      _keyHomeSectionOrder,
      _normalizeHomeSections(order),
    );
    notifyListeners();
  }

  bool getHighContrastEnabled() =>
      _isInitialized && (_prefs.getBool(_keyHighContrast) ?? false);
  bool getReduceMotionEnabled() =>
      _isInitialized && (_prefs.getBool(_keyReduceMotion) ?? false);
  bool getLargeTouchTargetsEnabled() =>
      _isInitialized && (_prefs.getBool(_keyLargeTouchTargets) ?? false);

  Future<void> setHighContrastEnabled(bool value) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyHighContrast, value);
    notifyListeners();
  }

  Future<void> setReduceMotionEnabled(bool value) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyReduceMotion, value);
    notifyListeners();
  }

  Future<void> setLargeTouchTargetsEnabled(bool value) async {
    if (!_isInitialized) await init();
    await _prefs.setBool(_keyLargeTouchTargets, value);
    notifyListeners();
  }

  double getSubtitleScale() =>
      _isInitialized ? (_prefs.getDouble(_keySubtitleScale) ?? 1.0) : 1.0;
  int getSubtitleDelayMs() =>
      _isInitialized ? (_prefs.getInt(_keySubtitleDelayMs) ?? 0) : 0;
  double getSubtitleBackgroundOpacity() => _isInitialized
      ? (_prefs.getDouble(_keySubtitleBackground) ?? 0.72)
      : 0.72;

  Future<void> setSubtitleScale(double value) async {
    if (!_isInitialized) await init();
    await _prefs.setDouble(_keySubtitleScale, value.clamp(0.8, 1.8));
    notifyListeners();
  }

  Future<void> setSubtitleDelayMs(int value) async {
    if (!_isInitialized) await init();
    await _prefs.setInt(_keySubtitleDelayMs, value.clamp(-5000, 5000));
    notifyListeners();
  }

  Future<void> setSubtitleBackgroundOpacity(double value) async {
    if (!_isInitialized) await init();
    await _prefs.setDouble(_keySubtitleBackground, value.clamp(0.0, 1.0));
    notifyListeners();
  }

  Map<String, dynamic> getLocalWatchStats() {
    final history = getHistory();
    final watchedSeconds = history.fold<int>(
      0,
      (sum, item) => sum + item.watchedDurationSeconds,
    );
    final providers = <String, int>{};
    for (final item in history) {
      providers[item.provider] = (providers[item.provider] ?? 0) + 1;
    }
    return {
      'episodes': history.length,
      'completed': history.where((item) => item.isCompleted).length,
      'watchedSeconds': watchedSeconds,
      'providers': providers,
    };
  }

  List<AnimeItem> getPlaybackQueue() {
    if (!_isInitialized) return [];
    final raw = _prefs.getStringList(_keyPlaybackQueue) ?? [];
    return raw
        .map((value) {
          try {
            return AnimeItem.fromJson(json.decode(value));
          } catch (_) {
            return null;
          }
        })
        .whereType<AnimeItem>()
        .where(
          (item) =>
              item.directEpisodeId != null &&
              item.directEpisodeId!.trim().isNotEmpty,
        )
        .toList();
  }

  bool isInPlaybackQueue(String episodeId, {String provider = 'otakudesu'}) {
    if (episodeId.isEmpty || !_isInitialized) return false;
    return getPlaybackQueue().any(
      (item) => item.provider == provider && item.directEpisodeId == episodeId,
    );
  }

  Future<bool> togglePlaybackQueue(AnimeItem item) async {
    if (!_isInitialized) await init();
    final episodeId = item.directEpisodeId?.trim() ?? '';
    if (episodeId.isEmpty) return false;
    final queue = getPlaybackQueue();
    final index = queue.indexWhere(
      (entry) =>
          entry.provider == item.provider && entry.directEpisodeId == episodeId,
    );
    final added = index < 0;
    if (added) {
      queue.add(item);
    } else {
      queue.removeAt(index);
    }
    await _savePlaybackQueue(queue);
    notifyListeners();
    return added;
  }

  Future<void> removeFromPlaybackQueue(
    String episodeId, {
    String provider = 'otakudesu',
  }) async {
    if (!_isInitialized) await init();
    final queue = getPlaybackQueue()
      ..removeWhere(
        (item) =>
            item.provider == provider && item.directEpisodeId == episodeId,
      );
    await _savePlaybackQueue(queue);
    notifyListeners();
  }

  Future<void> movePlaybackQueueItem(int oldIndex, int newIndex) async {
    if (!_isInitialized) await init();
    final queue = getPlaybackQueue();
    if (oldIndex < 0 || oldIndex >= queue.length) return;
    final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
    if (target < 0 || target >= queue.length) return;
    final item = queue.removeAt(oldIndex);
    queue.insert(target, item);
    await _savePlaybackQueue(queue);
    notifyListeners();
  }

  Future<void> clearPlaybackQueue() async {
    if (!_isInitialized) await init();
    await _prefs.remove(_keyPlaybackQueue);
    notifyListeners();
  }

  Future<void> _savePlaybackQueue(List<AnimeItem> queue) =>
      _prefs.setStringList(
        _keyPlaybackQueue,
        queue.map((item) => json.encode(item.toJson())).toList(),
      );

  Future<void> markEpisodeWatched({
    required String animeId,
    required String episodeId,
    required String animeTitle,
    required String episodeTitle,
    required String poster,
    required String provider,
    required bool watched,
  }) async {
    if (!watched) {
      await removeFromHistory(episodeId, provider: provider);
      return;
    }
    await saveHistory(
      WatchHistoryItem(
        animeId: animeId,
        episodeId: episodeId,
        animeTitle: animeTitle,
        episodeTitle: episodeTitle,
        poster: poster,
        watchedTimestamp: DateTime.now().millisecondsSinceEpoch,
        progress: 1,
        provider: provider,
      ),
    );
  }

  Future<void> markEpisodesWatchedBulk({
    required String animeId,
    required String animeTitle,
    required String poster,
    required String provider,
    required List<EpisodeItem> episodes,
    required bool watched,
  }) async {
    if (!_isInitialized) await init();
    var history = getHistory();
    final episodeIds = episodes.map((episode) => episode.episodeId).toSet();
    history.removeWhere(
      (item) =>
          item.provider == provider && episodeIds.contains(item.episodeId),
    );
    if (watched) {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      history.insertAll(
        0,
        episodes.reversed.map(
          (episode) => WatchHistoryItem(
            animeId: animeId,
            episodeId: episode.episodeId,
            animeTitle: animeTitle,
            episodeTitle: episode.title,
            poster: poster,
            watchedTimestamp: timestamp,
            progress: 1,
            provider: provider,
          ),
        ),
      );
    }
    if (history.length > 50) history = history.sublist(0, 50);
    await _prefs.setStringList(
      _keyHistory,
      history.map((item) => json.encode(item.toJson())).toList(),
    );
    notifyListeners();
  }

  Map<String, String> _preferredServers() {
    if (!_isInitialized) return {};
    final raw = _prefs.getString(_keyPreferredServers);
    if (raw == null) return {};
    try {
      return Map<String, String>.from(json.decode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  String? getPreferredServer(String provider) => _preferredServers()[provider];

  Future<void> savePreferredServer(String provider, String serverTitle) async {
    if (!_isInitialized) await init();
    final values = _preferredServers()..[provider] = serverTitle;
    await _prefs.setString(_keyPreferredServers, json.encode(values));
    notifyListeners();
  }

  Map<String, Map<String, dynamic>> getProviderHealth() {
    if (!_isInitialized) return {};
    final raw = _prefs.getString(_keyProviderHealth);
    if (raw == null) return {};
    try {
      final decoded = json.decode(raw) as Map;
      return decoded.map(
        (key, value) =>
            MapEntry(key.toString(), Map<String, dynamic>.from(value as Map)),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> recordProviderRequest(
    String provider, {
    required bool success,
    String? error,
  }) async {
    if (!_isInitialized) await init();
    final health = getProviderHealth();
    final current = health[provider] ?? <String, dynamic>{};
    final successes = (current['successes'] as num?)?.toInt() ?? 0;
    final failures = (current['failures'] as num?)?.toInt() ?? 0;
    health[provider] = <String, dynamic>{
      'successes': success ? successes + 1 : successes,
      'failures': success ? failures : failures + 1,
      'lastSuccess': success
          ? DateTime.now().toIso8601String()
          : current['lastSuccess'],
      'lastFailure': success
          ? current['lastFailure']
          : DateTime.now().toIso8601String(),
      'lastError': success ? null : (error ?? 'Request gagal'),
    };
    await _prefs.setString(_keyProviderHealth, json.encode(health));
    notifyListeners();
  }

  Map<String, String> _downloadPublicPaths() {
    if (!_isInitialized) return {};
    final raw = _prefs.getString(_keyDownloadPublicPaths);
    if (raw == null) return {};
    try {
      return Map<String, String>.from(json.decode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  String? getDownloadPublicPath(String taskId) =>
      _downloadPublicPaths()[taskId];

  Future<void> saveDownloadPublicPath(String taskId, String path) async {
    if (!_isInitialized) await init();
    final paths = _downloadPublicPaths()..[taskId] = path;
    await _prefs.setString(_keyDownloadPublicPaths, json.encode(paths));
    notifyListeners();
  }

  Future<void> removeDownloadPublicPath(String taskId) async {
    if (!_isInitialized) await init();
    final paths = _downloadPublicPaths()..remove(taskId);
    await _prefs.setString(_keyDownloadPublicPaths, json.encode(paths));
    notifyListeners();
  }

  Map<String, String> _downloadValidationErrors() {
    if (!_isInitialized) return {};
    final raw = _prefs.getString(_keyDownloadValidationErrors);
    if (raw == null) return {};
    try {
      return Map<String, String>.from(json.decode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  String? getDownloadValidationError(String taskId) =>
      _downloadValidationErrors()[taskId];

  Future<void> saveDownloadValidationError(
    String taskId,
    String message,
  ) async {
    if (!_isInitialized) await init();
    final errors = _downloadValidationErrors()..[taskId] = message;
    await _prefs.setString(_keyDownloadValidationErrors, json.encode(errors));
    notifyListeners();
  }

  Future<void> removeDownloadValidationError(String taskId) async {
    if (!_isInitialized) await init();
    final errors = _downloadValidationErrors()..remove(taskId);
    await _prefs.setString(_keyDownloadValidationErrors, json.encode(errors));
    notifyListeners();
  }

  List<AnimeItem> searchLocalAnime(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.length < 2) return [];
    final indexed = <String, AnimeItem>{};
    void add(AnimeItem item) {
      if (!item.title.toLowerCase().contains(normalized)) return;
      indexed['${item.provider}::${item.animeId}'] = item;
    }

    for (final item in getSubscriptions()) {
      add(item);
    }
    for (final item in getWatchLater()) {
      add(item);
    }
    for (final item in getLikedItems()) {
      add(item);
    }
    for (final item in getPlaybackQueue()) {
      add(item);
    }
    for (final folder in getCollectionFolders().values) {
      for (final item in folder) {
        add(item);
      }
    }
    for (final item in getHistory()) {
      add(
        AnimeItem(
          title: item.animeTitle,
          poster: item.poster,
          animeId: item.animeId,
          directEpisodeId: item.episodeId,
          provider: item.provider,
        ),
      );
    }
    return indexed.values.toList();
  }

  // ==========================================
  // SEARCH HISTORY
  // ==========================================

  List<String> getSearchHistory() {
    if (!_isInitialized) return [];
    return _prefs.getStringList(_keySearchHistory) ?? [];
  }

  Future<void> addSearchQuery(String query) async {
    if (query.trim().isEmpty || !_isInitialized) return;
    List<String> list = getSearchHistory();
    list.removeWhere((q) => q.toLowerCase() == query.trim().toLowerCase());
    list.insert(0, query.trim());
    if (list.length > 20) {
      list = list.sublist(0, 20);
    }
    await _prefs.setStringList(_keySearchHistory, list);
    notifyListeners();
  }

  Future<void> removeSearchQuery(String query) async {
    if (!_isInitialized) await init();
    final normalized = query.trim().toLowerCase();
    final list = getSearchHistory()
        .where((item) => item.trim().toLowerCase() != normalized)
        .toList();
    await _prefs.setStringList(_keySearchHistory, list);
    notifyListeners();
  }

  Future<void> clearSearchHistory() async {
    if (!_isInitialized) await init();
    await _prefs.remove(_keySearchHistory);
    notifyListeners();
  }

  // ==========================================
  // LOCAL BACKUP / RESTORE
  // ==========================================

  Future<String> exportBackup() async {
    if (!_isInitialized) await init();
    final payload = <String, dynamic>{
      'format': backupFormat,
      'version': backupVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'data': <String, dynamic>{
        'subscriptions': getSubscriptions()
            .map((item) => item.toJson())
            .toList(),
        'seriesStatuses': getSeriesStatuses(),
        'history': getHistory().map((item) => item.toJson()).toList(),
        'watchLater': getWatchLater().map((item) => item.toJson()).toList(),
        'likedIds': getLikedIds(),
        'likedItems': getLikedItems().map((item) => item.toJson()).toList(),
        'selectedProvider': getSelectedProvider(),
        'adultContentAcknowledged': hasAcknowledgedAdultContent(),
        'searchHistory': getSearchHistory(),
        'rateLimitNoticeAcknowledged': hasAcknowledgedRateLimitNotice(),
        'autoplayNext': getAutoplayNext(),
        'playbackQueue': getPlaybackQueue()
            .map((item) => item.toJson())
            .toList(),
        'preferredServers': _preferredServers(),
        'collectionFolders': getCollectionFolders().map(
          (name, items) =>
              MapEntry(name, items.map((item) => item.toJson()).toList()),
        ),
        'playbackMarkers': json.decode(
          _prefs.getString(_keyPlaybackMarkers) ?? '{}',
        ),
        'wifiOnlyDownloads': getWifiOnlyDownloads(),
        'downloadRetries': getDownloadRetries(),
        'preferredQuality': getPreferredQuality(),
        'textScale': getTextScale(),
        'privacyShield': getPrivacyShieldEnabled(),
        'nextEpisodeCountdown': getNextEpisodeCountdown(),
        'pictureInPicture': getPictureInPictureEnabled(),
        'dataSaver': getDataSaverEnabled(),
        'downloadConcurrency': getDownloadConcurrency(),
        'minimumFreeSpaceMb': getMinimumFreeSpaceMb(),
        'autoDeleteWatchedDownloads': getAutoDeleteWatchedDownloads(),
        'sessionRestoreEnabled': getSessionRestoreEnabled(),
        'mediaNotification': getMediaNotificationEnabled(),
        'playbackBookmarks': getPlaybackBookmarks()
            .map((item) => item.toJson())
            .toList(),
        'homeSectionOrder': getHomeSectionOrder(),
        'highContrast': getHighContrastEnabled(),
        'reduceMotion': getReduceMotionEnabled(),
        'largeTouchTargets': getLargeTouchTargetsEnabled(),
        'subtitleScale': getSubtitleScale(),
        'subtitleDelayMs': getSubtitleDelayMs(),
        'subtitleBackground': getSubtitleBackgroundOpacity(),
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<BackupImportResult> importBackup(String rawBackup) async {
    if (!_isInitialized) await init();

    final dynamic decoded;
    try {
      decoded = json.decode(rawBackup);
    } on FormatException {
      throw const FormatException('Teks backup bukan JSON yang valid.');
    }
    if (decoded is! Map || decoded['format'] != backupFormat) {
      throw const FormatException('Format backup bukan milik AnimeTube.');
    }
    final version = (decoded['version'] as num?)?.toInt();
    if (version == null || version < 1 || version > backupVersion) {
      throw const FormatException('Versi backup belum didukung aplikasi ini.');
    }
    final data = decoded['data'];
    if (data is! Map) {
      throw const FormatException('Isi backup tidak lengkap.');
    }

    List<Map<String, dynamic>> objectList(dynamic value) {
      if (value is! List) return [];
      return value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    final subscriptions = objectList(
      data['subscriptions'],
    ).map(AnimeItem.fromJson).where((item) => item.animeId.isNotEmpty).toList();
    final history = objectList(data['history'])
        .map(WatchHistoryItem.fromJson)
        .where((item) => item.episodeId.isNotEmpty)
        .take(50)
        .toList();
    final watchLater = objectList(
      data['watchLater'],
    ).map(AnimeItem.fromJson).where((item) => item.animeId.isNotEmpty).toList();
    final playbackQueue = objectList(data['playbackQueue'])
        .map(AnimeItem.fromJson)
        .where(
          (item) =>
              item.directEpisodeId != null && item.directEpisodeId!.isNotEmpty,
        )
        .take(100)
        .toList();
    final playbackBookmarks = objectList(data['playbackBookmarks'])
        .map(PlaybackBookmark.fromJson)
        .where((item) => item.episodeId.isNotEmpty)
        .take(200)
        .toList();
    final liked = data['likedIds'] is List
        ? (data['likedIds'] as List).map((item) => item.toString()).toList()
        : <String>[];
    final likedItems = objectList(
      data['likedItems'],
    ).map(AnimeItem.fromJson).toList();
    final searchHistory = data['searchHistory'] is List
        ? (data['searchHistory'] as List)
              .map((item) => item.toString().trim())
              .where((item) => item.isNotEmpty)
              .take(20)
              .toList()
        : <String>[];
    final provider = data['selectedProvider']?.toString();
    final adultContentAcknowledged = data['adultContentAcknowledged'] == true;
    final providerConfig = provider == null
        ? null
        : AnimeProviders.byId(provider);
    final validProvider =
        provider != null &&
            AnimeProviders.isSelectable(provider) &&
            (providerConfig?.ageRestricted != true || adultContentAcknowledged)
        ? provider
        : AnimeProviders.fallbackId;
    const allowedQualities = {'auto', '360p', '480p', '720p', '1080p'};
    final restoredQuality = data['preferredQuality']?.toString() ?? 'auto';
    final collectionFolders = <String, List<Map<String, dynamic>>>{};
    if (data['collectionFolders'] is Map) {
      for (final entry in (data['collectionFolders'] as Map).entries.take(30)) {
        final name = entry.key.toString().trim();
        if (name.isEmpty || entry.value is! List) continue;
        collectionFolders[name] = (entry.value as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .where((item) => AnimeItem.fromJson(item).animeId.isNotEmpty)
            .take(200)
            .toList();
      }
    }

    await Future.wait([
      _prefs.setStringList(
        _keySubscriptions,
        subscriptions.map((item) => json.encode(item.toJson())).toList(),
      ),
      _prefs.setStringList(
        _keyHistory,
        history.map((item) => json.encode(item.toJson())).toList(),
      ),
      _prefs.setStringList(
        _keyWatchLater,
        watchLater.map((item) => json.encode(item.toJson())).toList(),
      ),
      _prefs.setStringList(_keyLiked, liked),
      _prefs.setStringList(
        _keyLikedMetadata,
        likedItems.map((item) => json.encode(item.toJson())).toList(),
      ),
      _prefs.setString(_keyProvider, validProvider),
      _prefs.setBool(_keyAdultContentAcknowledged, adultContentAcknowledged),
      _prefs.setStringList(_keySearchHistory, searchHistory),
      _prefs.setBool(
        _keyRateLimitNoticeAcknowledged,
        data['rateLimitNoticeAcknowledged'] == true,
      ),
      _prefs.setBool(_keyAutoplayNext, data['autoplayNext'] == true),
      _prefs.setStringList(
        _keyPlaybackQueue,
        playbackQueue.map((item) => json.encode(item.toJson())).toList(),
      ),
      _prefs.setString(
        _keyPreferredServers,
        json.encode(
          data['preferredServers'] is Map
              ? Map<String, dynamic>.from(data['preferredServers'] as Map)
              : <String, dynamic>{},
        ),
      ),
      _prefs.setString(_keyCollectionFolders, json.encode(collectionFolders)),
      _prefs.setString(
        _keySeriesStatuses,
        json.encode(_validatedStatuses(data['seriesStatuses'])),
      ),
      _prefs.setString(
        _keyPlaybackMarkers,
        json.encode(
          data['playbackMarkers'] is Map
              ? Map<String, dynamic>.from(data['playbackMarkers'] as Map)
              : <String, dynamic>{},
        ),
      ),
      _prefs.setBool(_keyWifiOnlyDownloads, data['wifiOnlyDownloads'] == true),
      _prefs.setInt(
        _keyDownloadRetries,
        ((data['downloadRetries'] as num?)?.toInt() ?? 2).clamp(0, 5),
      ),
      _prefs.setString(
        _keyPreferredQuality,
        allowedQualities.contains(restoredQuality) ? restoredQuality : 'auto',
      ),
      _prefs.setDouble(
        _keyTextScale,
        ((data['textScale'] as num?)?.toDouble() ?? 1.0).clamp(0.9, 1.3),
      ),
      _prefs.setBool(_keyPrivacyShield, data['privacyShield'] == true),
      _prefs.setInt(
        _keyNextEpisodeCountdown,
        ((data['nextEpisodeCountdown'] as num?)?.toInt() ?? 5).clamp(0, 15),
      ),
      _prefs.setBool(_keyPictureInPicture, data['pictureInPicture'] == true),
      _prefs.setBool(_keyDataSaver, data['dataSaver'] == true),
      _prefs.setInt(
        _keyDownloadConcurrency,
        ((data['downloadConcurrency'] as num?)?.toInt() ?? 2).clamp(1, 3),
      ),
      _prefs.setInt(
        _keyMinimumFreeSpaceMb,
        ((data['minimumFreeSpaceMb'] as num?)?.toInt() ?? 512).clamp(128, 4096),
      ),
      _prefs.setBool(
        _keyAutoDeleteWatchedDownloads,
        data['autoDeleteWatchedDownloads'] == true,
      ),
      _prefs.setBool(
        _keySessionRestoreEnabled,
        data['sessionRestoreEnabled'] != false,
      ),
      _prefs.setBool(_keyMediaNotification, data['mediaNotification'] == true),
      _prefs.setStringList(
        _keyPlaybackBookmarks,
        playbackBookmarks.map((item) => json.encode(item.toJson())).toList(),
      ),
      _prefs.setStringList(
        _keyHomeSectionOrder,
        _normalizeHomeSections(
          data['homeSectionOrder'] is List
              ? (data['homeSectionOrder'] as List)
                    .map((item) => item.toString())
                    .toList()
              : null,
        ),
      ),
      _prefs.setBool(_keyHighContrast, data['highContrast'] == true),
      _prefs.setBool(_keyReduceMotion, data['reduceMotion'] == true),
      _prefs.setBool(_keyLargeTouchTargets, data['largeTouchTargets'] == true),
      _prefs.setDouble(
        _keySubtitleScale,
        ((data['subtitleScale'] as num?)?.toDouble() ?? 1.0).clamp(0.8, 1.8),
      ),
      _prefs.setInt(
        _keySubtitleDelayMs,
        ((data['subtitleDelayMs'] as num?)?.toInt() ?? 0).clamp(-5000, 5000),
      ),
      _prefs.setDouble(
        _keySubtitleBackground,
        ((data['subtitleBackground'] as num?)?.toDouble() ?? 0.72).clamp(
          0.0,
          1.0,
        ),
      ),
      _prefs.setInt(_keySchemaVersion, currentSchemaVersion),
    ]);
    notifyListeners();

    return BackupImportResult(
      subscriptions: subscriptions.length,
      history: history.length,
      watchLater: watchLater.length,
      liked: liked.length,
      searchHistory: searchHistory.length,
    );
  }
}
