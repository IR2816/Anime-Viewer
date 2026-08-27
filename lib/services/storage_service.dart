import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';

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

  static const String _keySubscriptions = 'yt_subscriptions';
  static const String _keyHistory = 'yt_watch_history';
  static const String _keyWatchLater = 'yt_watch_later';
  static const String _keyLiked = 'yt_liked_items';
  static const String _keyProvider = 'yt_selected_provider';
  static const String _keyAdultContentAcknowledged =
      'yt_adult_content_acknowledged';
  static const String _keySearchHistory = 'yt_search_history';
  static const String _keyRateLimitNoticeAcknowledged =
      'yt_rate_limit_notice_acknowledged';
  static const String _keyApiRequestTimestamps = 'yt_api_request_timestamps';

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
    _isInitialized = true;
    _safeNotifyListeners();
  }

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

  Future<bool> toggleLike(String id, {String provider = 'otakudesu'}) async {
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
    await _prefs.setStringList(_keyLiked, liked);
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
        'history': getHistory().map((item) => item.toJson()).toList(),
        'watchLater': getWatchLater().map((item) => item.toJson()).toList(),
        'likedIds': getLikedIds(),
        'selectedProvider': getSelectedProvider(),
        'adultContentAcknowledged': hasAcknowledgedAdultContent(),
        'searchHistory': getSearchHistory(),
        'rateLimitNoticeAcknowledged': hasAcknowledgedRateLimitNotice(),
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
    final liked = data['likedIds'] is List
        ? (data['likedIds'] as List).map((item) => item.toString()).toList()
        : <String>[];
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
      _prefs.setString(_keyProvider, validProvider),
      _prefs.setBool(_keyAdultContentAcknowledged, adultContentAcknowledged),
      _prefs.setStringList(_keySearchHistory, searchHistory),
      _prefs.setBool(
        _keyRateLimitNoticeAcknowledged,
        data['rateLimitNoticeAcknowledged'] == true,
      ),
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
