import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import '../models/anime_model.dart';
import 'storage_service.dart';

class AnimeApiException implements Exception {
  final String message;
  final int? retryAfterSeconds;

  const AnimeApiException(this.message, {this.retryAfterSeconds});

  @override
  String toString() => message;
}

class CacheEntry {
  final dynamic data;
  final DateTime timestamp;

  CacheEntry({required this.data, required this.timestamp});

  bool isExpired(Duration ttl) {
    return DateTime.now().difference(timestamp) > ttl;
  }
}

class AnimeApiService extends ChangeNotifier {
  static final AnimeApiService _instance = AnimeApiService._internal();
  factory AnimeApiService() => _instance;
  AnimeApiService._internal();

  static const String baseUrl = 'https://www.sankavollerei.web.id';
  static const Duration cacheTtl = Duration(minutes: 5);

  // Rate limit constants: Max 50 per minute allowed by server.
  // We use a safe threshold of 45 requests per 60-second sliding window.
  static const int maxRequestsPerWindow = 45;
  static const Duration windowDuration = Duration(seconds: 60);
  static const Duration manualRefreshCooldown = Duration(seconds: 5);

  final StorageService _storage = StorageService();
  http.Client _httpClient = http.Client();
  final Map<String, CacheEntry> _cache = {};
  final Map<String, Future<dynamic>> _inFlightRequests = {};
  final Map<String, DateTime> _lastManualRefresh = {};
  final List<DateTime> _requestTimestamps = [];
  Future<void>? _restoreRateLimitFuture;
  DateTime? _serverCooldownUntil;

  @visibleForTesting
  set httpClientForTesting(http.Client client) => _httpClient = client;

  int get remainingRequests {
    _cleanOldTimestamps();
    final remaining = maxRequestsPerWindow - _requestTimestamps.length;
    return remaining < 0 ? 0 : remaining;
  }

  int get usedRequestsInWindow {
    _cleanOldTimestamps();
    return _requestTimestamps.length;
  }

  int get secondsUntilReset {
    _cleanOldTimestamps();
    if (_requestTimestamps.isEmpty) return 0;
    final oldest = _requestTimestamps.first;
    final elapsed = DateTime.now().difference(oldest);
    final remaining = windowDuration - elapsed;
    return remaining.inSeconds > 0 ? remaining.inSeconds : 0;
  }

  int get serverCooldownSeconds {
    final cooldown = _serverCooldownUntil;
    if (cooldown == null) return 0;
    final remaining = cooldown.difference(DateTime.now()).inSeconds;
    return remaining > 0 ? remaining : 0;
  }

  static String readableError(Object error) {
    if (error is AnimeApiException) return error.message;
    if (error is TimeoutException) {
      return 'Server terlalu lama merespons. Coba lagi beberapa saat.';
    }
    return 'Konten belum dapat dimuat. Periksa koneksi lalu coba lagi.';
  }

  void _cleanOldTimestamps() {
    final now = DateTime.now();
    _requestTimestamps.removeWhere((t) => now.difference(t) > windowDuration);
  }

  Future<void> _restoreRateLimitState() {
    return _restoreRateLimitFuture ??= () async {
      final persisted = _storage.getApiRequestTimestamps();
      _requestTimestamps
        ..clear()
        ..addAll(persisted);
      _cleanOldTimestamps();
    }();
  }

  void _safeNotifyListeners() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      notifyListeners();
    });
  }

  /// Ensures we never exceed 45 requests in any 60-second sliding window.
  /// If limit is reached, it automatically pauses and waits for the window to clear.
  Future<void> _enforceRateLimit() async {
    await _restoreRateLimitState();
    while (true) {
      _cleanOldTimestamps();

      if (_requestTimestamps.length < maxRequestsPerWindow) {
        _requestTimestamps.add(DateTime.now());
        await _storage.saveApiRequestTimestamps(_requestTimestamps);
        _safeNotifyListeners();
        break;
      }

      // We reached the rate limit ceiling! Calculate exact wait duration.
      final oldest = _requestTimestamps.first;
      final waitDuration =
          windowDuration -
          DateTime.now().difference(oldest) +
          const Duration(milliseconds: 200);

      if (kDebugMode) {
        print(
          '[RATE LIMIT GUARD] Cap reached ($maxRequestsPerWindow/50). Auto-waiting ${waitDuration.inSeconds}s to protect from ban...',
        );
      }

      // Wait until oldest request rolls off the 60s window
      await Future.delayed(
        waitDuration > Duration.zero
            ? waitDuration
            : const Duration(milliseconds: 500),
      );
    }
  }

  void clearCache() {
    _cache.clear();
    _safeNotifyListeners();
  }

  int get cacheSize => _cache.length;

  Future<AnimeDetail> getDetailForProvider(
    String animeId, {
    required String provider,
    bool forceRefresh = false,
  }) {
    switch (provider) {
      case 'samehadaku':
        return getSamehadakuDetail(animeId, forceRefresh: forceRefresh);
      case 'donghua':
        return getDonghuaDetail(animeId, forceRefresh: forceRefresh);
      default:
        return getAnimeDetail(
          animeId,
          provider: provider,
          forceRefresh: forceRefresh,
        );
    }
  }

  Future<EpisodeStreamData> getEpisodeForProvider(
    String episodeId, {
    required String provider,
    bool forceRefresh = false,
  }) {
    switch (provider) {
      case 'samehadaku':
        return getSamehadakuEpisode(episodeId, forceRefresh: forceRefresh);
      case 'donghua':
        return getDonghuaEpisode(episodeId, forceRefresh: forceRefresh);
      default:
        return getEpisodeStream(
          episodeId,
          provider: provider,
          forceRefresh: forceRefresh,
        );
    }
  }

  Future<dynamic> _fetchJson(String path, {bool forceRefresh = false}) async {
    final fullUrl = '$baseUrl$path';

    final serverWait = serverCooldownSeconds;
    if (serverWait > 0) {
      throw AnimeApiException(
        'Server meminta jeda. Coba lagi dalam $serverWait detik.',
        retryAfterSeconds: serverWait,
      );
    }

    final cached = _cache[fullUrl];
    if (!forceRefresh && cached != null && !cached.isExpired(cacheTtl)) {
      if (kDebugMode) {
        print('[API CACHE HIT - 0 Rate Limit Cost] $fullUrl');
      }
      return cached.data;
    }

    // Share one Future when several widgets request the same URL together.
    // This prevents duplicate network calls before the first response can be
    // written to cache. Force refresh also joins an already-running request.
    final existingRequest = _inFlightRequests[fullUrl];
    if (existingRequest != null) return existingRequest;

    if (forceRefresh) {
      final now = DateTime.now();
      final lastRefresh = _lastManualRefresh[fullUrl];
      if (lastRefresh != null) {
        final wait = manualRefreshCooldown - now.difference(lastRefresh);
        if (wait > Duration.zero) {
          final seconds = wait.inSeconds + 1;
          throw AnimeApiException(
            'Tunggu $seconds detik sebelum memuat ulang.',
            retryAfterSeconds: seconds,
          );
        }
      }
      _lastManualRefresh[fullUrl] = now;
    }

    final request = _performFetch(fullUrl);
    _inFlightRequests[fullUrl] = request;
    try {
      return await request;
    } finally {
      if (identical(_inFlightRequests[fullUrl], request)) {
        _inFlightRequests.remove(fullUrl);
      }
    }
  }

  Future<dynamic> _performFetch(String fullUrl) async {
    await _enforceRateLimit();

    if (kDebugMode) {
      print(
        '[API FETCH] (Used: $usedRequestsInWindow/$maxRequestsPerWindow, Remaining: $remainingRequests) $fullUrl',
      );
    }

    try {
      final response = await _httpClient
          .get(
            Uri.parse(fullUrl),
            headers: {
              'Accept': 'application/json',
              'User-Agent': 'AnimeViewerApp/1.0',
            },
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = json.decode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw const AnimeApiException(
            'Format respons server tidak dikenali.',
          );
        }
        _cache[fullUrl] = CacheEntry(data: decoded, timestamp: DateTime.now());
        _safeNotifyListeners();
        return decoded;
      } else if (response.statusCode == 429) {
        final retryAfter = int.tryParse(response.headers['retry-after'] ?? '');
        final waitSeconds = (retryAfter ?? 60).clamp(1, 300);
        _serverCooldownUntil = DateTime.now().add(
          Duration(seconds: waitSeconds),
        );
        _safeNotifyListeners();
        throw AnimeApiException(
          'Batas request server tercapai. Coba lagi dalam $waitSeconds detik.',
          retryAfterSeconds: waitSeconds,
        );
      } else {
        throw Exception(
          'API Server Error (${response.statusCode}): ${response.reasonPhrase}',
        );
      }
    } catch (e) {
      if (kDebugMode) {
        print('[API ERROR] $fullUrl : $e');
      }
      // If we have expired cached data, return it as fallback on network failure
      if (_cache.containsKey(fullUrl)) {
        return _cache[fullUrl]!.data;
      }
      rethrow;
    }
  }

  // ==========================================
  // OTAKUDESU ENDPOINTS (Primary)
  // ==========================================

  /// Fetch Otakudesu Home (ongoing + completed)
  Future<Map<String, dynamic>> getOtakudesuHome({
    bool forceRefresh = false,
  }) async {
    final json = await _fetchJson('/anime/home', forceRefresh: forceRefresh);
    final data = json['data'] ?? {};

    List<AnimeItem> ongoingList = [];
    if (data['ongoing'] != null && data['ongoing']['animeList'] is List) {
      for (var item in data['ongoing']['animeList']) {
        ongoingList.add(AnimeItem.fromJson(item, provider: 'otakudesu'));
      }
    }

    List<AnimeItem> completedList = [];
    if (data['completed'] != null && data['completed']['animeList'] is List) {
      for (var item in data['completed']['animeList']) {
        completedList.add(AnimeItem.fromJson(item, provider: 'otakudesu'));
      }
    }

    return {'ongoing': ongoingList, 'completed': completedList};
  }

  /// Fetch Ongoing Anime list by page
  Future<List<AnimeItem>> getOngoingAnime({
    int page = 1,
    bool forceRefresh = false,
  }) async {
    final json = await _fetchJson(
      '/anime/ongoing-anime?page=$page',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};
    List<AnimeItem> list = [];
    if (data['animeList'] is List) {
      for (var item in data['animeList']) {
        list.add(AnimeItem.fromJson(item, provider: 'otakudesu'));
      }
    }
    return list;
  }

  /// Fetch Completed Anime list by page
  Future<List<AnimeItem>> getCompletedAnime({
    int page = 1,
    bool forceRefresh = false,
  }) async {
    final json = await _fetchJson(
      '/anime/complete-anime?page=$page',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};
    List<AnimeItem> list = [];
    if (data['animeList'] is List) {
      for (var item in data['animeList']) {
        list.add(AnimeItem.fromJson(item, provider: 'otakudesu'));
      }
    }
    return list;
  }

  /// Fetch Weekly Schedule
  Future<List<ScheduleDay>> getSchedule({bool forceRefresh = false}) async {
    final json = await _fetchJson(
      '/anime/schedule',
      forceRefresh: forceRefresh,
    );
    return parseScheduleResponse(json);
  }

  @visibleForTesting
  List<ScheduleDay> parseScheduleResponse(dynamic json) {
    if (json is! Map) {
      throw const AnimeApiException('Format jadwal tidak dikenali.');
    }
    final data = json['data'];
    final dynamic rawSchedule = data is List
        ? data
        : data is Map
        ? data['scheduleList'] ?? data['schedule_list']
        : null;
    if (rawSchedule is! List) {
      throw const AnimeApiException('Data jadwal tidak tersedia.');
    }
    List<ScheduleDay> schedules = [];
    for (final dayJson in rawSchedule) {
      if (dayJson is Map) {
        schedules.add(
          ScheduleDay.fromJson(
            Map<String, dynamic>.from(dayJson),
            provider: 'otakudesu',
          ),
        );
      }
    }
    return schedules;
  }

  /// Fetch Anime Detail
  Future<AnimeDetail> getAnimeDetail(
    String slug, {
    bool forceRefresh = false,
    String provider = 'otakudesu',
  }) async {
    final cleanSlug = Uri.encodeComponent(slug.trim());
    final json = await _fetchJson(
      '/anime/anime/$cleanSlug',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};
    return AnimeDetail.fromJson(data, slug, provider: provider);
  }

  /// Fetch Episode Stream data
  Future<EpisodeStreamData> getEpisodeStream(
    String episodeSlug, {
    bool forceRefresh = false,
    String provider = 'otakudesu',
  }) async {
    final cleanSlug = Uri.encodeComponent(episodeSlug.trim());
    final json = await _fetchJson(
      '/anime/episode/$cleanSlug',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};
    return EpisodeStreamData.fromJson(data, episodeSlug, provider: provider);
  }

  /// Fetch Server Stream URL
  Future<String?> getServerStreamUrl(String serverId) async {
    try {
      final json = await _fetchJson('/anime/server/$serverId');
      if (json['data'] != null && json['data']['url'] != null) {
        return json['data']['url'].toString();
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Search Anime by keyword
  Future<List<AnimeItem>> searchAnime(
    String keyword, {
    String provider = 'otakudesu',
  }) async {
    if (keyword.trim().isEmpty) return [];

    if (provider == 'samehadaku') {
      return searchSamehadaku(keyword);
    } else if (provider == 'donghua') {
      return searchDonghua(keyword);
    }

    final clean = Uri.encodeComponent(keyword.trim());
    final json = await _fetchJson('/anime/search/$clean');
    final data = json['data'] ?? {};
    List<AnimeItem> results = [];
    if (data['animeList'] is List) {
      for (var item in data['animeList']) {
        results.add(AnimeItem.fromJson(item, provider: provider));
      }
    }
    return results;
  }

  /// Fetch all genres
  Future<List<GenreItem>> getGenres({bool forceRefresh = false}) async {
    final json = await _fetchJson('/anime/genre', forceRefresh: forceRefresh);
    return parseGenreResponse(json);
  }

  @visibleForTesting
  List<GenreItem> parseGenreResponse(dynamic json) {
    if (json is! Map) {
      throw const AnimeApiException('Format genre tidak dikenali.');
    }
    final data = json['data'];
    final dynamic rawGenres = data is List
        ? data
        : data is Map
        ? data['genreList'] ?? data['genre_list']
        : null;
    if (rawGenres is! List) {
      throw const AnimeApiException('Data genre tidak tersedia.');
    }
    List<GenreItem> genres = [];
    for (final genreJson in rawGenres) {
      if (genreJson is Map) {
        genres.add(GenreItem.fromJson(Map<String, dynamic>.from(genreJson)));
      }
    }
    return genres;
  }

  /// Fetch anime by genre
  Future<List<AnimeItem>> getAnimeByGenre(
    String genreSlug, {
    int page = 1,
  }) async {
    final clean = Uri.encodeComponent(genreSlug.trim());
    final json = await _fetchJson('/anime/genre/$clean?page=$page');
    final data = json['data'] ?? {};
    List<AnimeItem> list = [];
    if (data['animeList'] is List) {
      for (var item in data['animeList']) {
        list.add(AnimeItem.fromJson(item, provider: 'otakudesu'));
      }
    }
    return list;
  }

  // ==========================================
  // SAMEHADAKU ENDPOINTS
  // ==========================================

  Future<Map<String, dynamic>> getSamehadakuHome({
    bool forceRefresh = false,
  }) async {
    final json = await _fetchJson(
      '/anime/samehadaku/home',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};

    List<AnimeItem> recentList = [];
    if (data['recent'] != null && data['recent']['animeList'] is List) {
      for (var item in data['recent']['animeList']) {
        recentList.add(AnimeItem.fromJson(item, provider: 'samehadaku'));
      }
    }

    List<AnimeItem> top10List = [];
    if (data['top10'] != null && data['top10']['animeList'] is List) {
      for (var item in data['top10']['animeList']) {
        top10List.add(AnimeItem.fromJson(item, provider: 'samehadaku'));
      }
    }

    List<AnimeItem> movieList = [];
    if (data['movie'] != null && data['movie']['animeList'] is List) {
      for (var item in data['movie']['animeList']) {
        movieList.add(AnimeItem.fromJson(item, provider: 'samehadaku'));
      }
    }

    return {'recent': recentList, 'top10': top10List, 'movie': movieList};
  }

  Future<List<AnimeItem>> searchSamehadaku(String query, {int page = 1}) async {
    final clean = Uri.encodeComponent(query.trim());
    final json = await _fetchJson(
      '/anime/samehadaku/search?q=$clean&page=$page',
    );
    final data = json['data'] ?? {};
    List<AnimeItem> results = [];
    if (data['animeList'] is List) {
      for (var item in data['animeList']) {
        results.add(AnimeItem.fromJson(item, provider: 'samehadaku'));
      }
    }
    return results;
  }

  Future<AnimeDetail> getSamehadakuDetail(
    String animeId, {
    bool forceRefresh = false,
  }) async {
    final clean = Uri.encodeComponent(animeId.trim());
    final json = await _fetchJson(
      '/anime/samehadaku/anime/$clean',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};
    return AnimeDetail.fromJson(data, animeId, provider: 'samehadaku');
  }

  Future<EpisodeStreamData> getSamehadakuEpisode(
    String episodeId, {
    bool forceRefresh = false,
  }) async {
    final clean = Uri.encodeComponent(episodeId.trim());
    final json = await _fetchJson(
      '/anime/samehadaku/episode/$clean',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};
    return EpisodeStreamData.fromJson(data, episodeId, provider: 'samehadaku');
  }

  // ==========================================
  // DONGHUA ENDPOINTS
  // ==========================================

  Future<List<AnimeItem>> getDonghuaHome({
    int page = 1,
    bool forceRefresh = false,
  }) async {
    final json = await _fetchJson(
      '/anime/donghua/home/$page',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};
    List<AnimeItem> list = [];
    if (data['animeList'] is List) {
      for (var item in data['animeList']) {
        list.add(AnimeItem.fromJson(item, provider: 'donghua'));
      }
    }
    return list;
  }

  Future<List<AnimeItem>> searchDonghua(String query, {int page = 1}) async {
    final clean = Uri.encodeComponent(query.trim());
    final json = await _fetchJson('/anime/donghua/search/$clean/$page');
    final data = json['data'] ?? {};
    List<AnimeItem> list = [];
    if (data['animeList'] is List) {
      for (var item in data['animeList']) {
        list.add(AnimeItem.fromJson(item, provider: 'donghua'));
      }
    }
    return list;
  }

  Future<AnimeDetail> getDonghuaDetail(
    String slug, {
    bool forceRefresh = false,
  }) async {
    final clean = Uri.encodeComponent(slug.trim());
    final json = await _fetchJson(
      '/anime/donghua/detail/$clean',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};
    return AnimeDetail.fromJson(data, slug, provider: 'donghua');
  }

  Future<EpisodeStreamData> getDonghuaEpisode(
    String slug, {
    bool forceRefresh = false,
  }) async {
    final clean = Uri.encodeComponent(slug.trim());
    final json = await _fetchJson(
      '/anime/donghua/episode/$clean',
      forceRefresh: forceRefresh,
    );
    final data = json['data'] ?? {};
    return EpisodeStreamData.fromJson(data, slug, provider: 'donghua');
  }
}
