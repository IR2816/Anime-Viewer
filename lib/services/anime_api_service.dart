import 'dart:async';

import '../utils/download_file_type.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show parseHttpDate;
import 'package:background_downloader/background_downloader.dart';

import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../models/jikan_anime_info.dart';
import 'storage_service.dart';
import 'ab_download_service.dart';
import 'api_request_queue.dart';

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
  int? _cachedByteSize;

  CacheEntry({required this.data, required this.timestamp});

  bool isExpired(Duration ttl) {
    return DateTime.now().difference(timestamp) > ttl;
  }

  int get payloadBytes {
    final cached = _cachedByteSize;
    if (cached != null) return cached;
    final computed = utf8.encode(json.encode(data)).length;
    _cachedByteSize = computed;
    return computed;
  }
}

class AnimeApiService extends ChangeNotifier {
  static final AnimeApiService _instance = AnimeApiService._internal();
  factory AnimeApiService() => _instance;
  AnimeApiService._internal();

  static const String baseUrl = 'https://www.sankavollerei.web.id';
  static const Duration cacheTtl = Duration(minutes: 5);

  // Rate limit constants: Max 30 per minute allowed by server (official docs).
  // We use a safe threshold of 26 requests per 60-second sliding window.
  static const int maxRequestsPerWindow = 26;
  static const Duration windowDuration = Duration(seconds: 60);
  static const Duration manualRefreshCooldown = Duration(seconds: 5);
  static const String downloadGroup = 'animetube_media';

  static const int maxMainCacheEntries = 120;
  static const int maxJikanCacheEntries = 80;

  final StorageService _storage = StorageService();
  http.Client _httpClient = http.Client();
  final Map<String, CacheEntry> _cache = {};
  static const String jikanBaseUrl = 'https://api.jikan.moe/v4';
  static const Duration jikanCacheTtl = Duration(minutes: 30);
  final Map<String, CacheEntry> _jikanCache = {};
  final Map<String, Future<dynamic>> _jikanInFlightRequests = {};
  final _jikanQueue = ApiRequestQueue(concurrency: 2);
  DateTime? _jikanCooldownUntil;
  final Map<String, Future<dynamic>> _inFlightRequests = {};
  final _requestQueue = ApiRequestQueue();
  final Map<String, DateTime> _lastManualRefresh = {};
  final List<DateTime> _requestTimestamps = [];
  Future<void>? _restoreRateLimitFuture;
  DateTime? _serverCooldownUntil;
  DateTime? _localRequestGateUntil;
  int _cacheHits = 0;
  int _networkRequestsThisSession = 0;
  bool _downloadsInitialized = false;
  Future<void>? _downloadInitialization;
  StreamSubscription<TaskUpdate>? _downloadUpdateSubscription;
  StreamSubscription<TaskUpdate>? _abUpdateSubscription;
  final _abDownloads = AbDownloadService();
  bool get usesAbDownloads =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool needsDownloadMigration(Task task) =>
      usesAbDownloads && !AbDownloadService.owns(task);
  final StreamController<TaskUpdate> _downloadUpdatesController =
      StreamController<TaskUpdate>.broadcast();
  final Set<String> _publishingDownloads = {};
  final Set<String> _validatingDownloads = {};
  final Set<String> _enqueueingDownloads = {};
  final Map<String, String> _downloadPublishErrors = {};
  final Map<String, String> _downloadContentErrors = {};

  @visibleForTesting
  set httpClientForTesting(http.Client client) => _httpClient = client;

  @visibleForTesting
  void resetTransientStateForTesting() {
    _cache.clear();
    _jikanCache.clear();
    _jikanInFlightRequests.clear();
    _jikanCooldownUntil = null;
    _inFlightRequests.clear();
    _lastManualRefresh.clear();
    _requestTimestamps.clear();
    _restoreRateLimitFuture = null;
    _serverCooldownUntil = null;
    _localRequestGateUntil = null;
    _cacheHits = 0;
    _networkRequestsThisSession = 0;
  }

  @visibleForTesting
  void activateRequestGateForTesting(Duration duration) {
    _localRequestGateUntil = DateTime.now().add(duration);
    _safeNotifyListeners();
  }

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
    final remaining = cooldown.difference(DateTime.now()).inMilliseconds;
    return remaining > 0 ? (remaining / 1000).ceil() : 0;
  }

  int get requestGateSeconds {
    final now = DateTime.now();
    final localMilliseconds =
        _localRequestGateUntil?.difference(now).inMilliseconds ?? 0;
    final localSeconds = localMilliseconds > 0
        ? (localMilliseconds / 1000).ceil()
        : 0;
    final serverSeconds = serverCooldownSeconds;
    return localSeconds > serverSeconds ? localSeconds : serverSeconds;
  }

  bool get isRequestGateActive => requestGateSeconds > 0;

  static String readableError(Object error) {
    if (error is AnimeApiException) return error.message;
    if (error is TimeoutException) {
      return 'Server terlalu lama merespons. Coba lagi beberapa saat.';
    }
    if (error is FormatException || error is TypeError || error is StateError) {
      return 'Format data provider berubah atau belum lengkap. Coba muat ulang atau gunakan sumber lain.';
    }
    if (error is http.ClientException) {
      return 'Koneksi ke server gagal. Periksa jaringan lalu coba lagi.';
    }
    return 'Konten belum dapat dimuat. Periksa koneksi lalu coba lagi.';
  }

  @visibleForTesting
  static String? downloadResponseValidationError({
    String? mimeType,
    Map<String, String>? responseHeaders,
  }) {
    final rawType = mimeType ?? responseHeaders?['content-type'] ?? '';
    final normalized = rawType.split(';').first.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    if (normalized == 'text/html' ||
        normalized == 'application/xhtml+xml' ||
        normalized == 'application/json' ||
        normalized == 'text/json') {
      return 'Server mengirim halaman web, bukan file video. Buka provider di Browser In-App lalu tekan tombol Download yang sebenarnya.';
    }
    return null;
  }

  void _cleanOldTimestamps() {
    final now = DateTime.now();
    _requestTimestamps.removeWhere((t) => now.difference(t) > windowDuration);
  }

  Future<void> _restoreRateLimitState() {
    return _restoreRateLimitFuture ??= () async {
      await _storage.init();
      _serverCooldownUntil = _storage.getApiServerCooldown();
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
      _checkServerCooldown();
      _cleanOldTimestamps();

      if (_requestTimestamps.length < maxRequestsPerWindow) {
        final wasBlocked = _localRequestGateUntil != null;
        _localRequestGateUntil = null;
        _requestTimestamps.add(DateTime.now());
        await _storage.saveApiRequestTimestamps(_requestTimestamps);
        if (wasBlocked || _requestTimestamps.isNotEmpty) {
          _safeNotifyListeners();
        }
        break;
      }

      // We reached the rate limit ceiling! Calculate exact wait duration.
      final oldest = _requestTimestamps.first;
      final waitDuration =
          windowDuration -
          DateTime.now().difference(oldest) +
          const Duration(milliseconds: 200);
      final gateUntil = DateTime.now().add(waitDuration);
      if (_localRequestGateUntil == null ||
          gateUntil.isAfter(_localRequestGateUntil!)) {
        _localRequestGateUntil = gateUntil;
        _safeNotifyListeners();
      }

      if (kDebugMode) {
        print(
          '[RATE LIMIT GUARD] Cap reached ($maxRequestsPerWindow/30). Auto-waiting ${waitDuration.inSeconds}s to protect from ban...',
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

  void _putCacheEntry(
    Map<String, CacheEntry> target,
    String key,
    dynamic data, {
    required Duration ttl,
    required int maxEntries,
  }) {
    if (target.length >= maxEntries && !target.containsKey(key)) {
      target.removeWhere((_, entry) => entry.isExpired(ttl));
      while (target.length >= maxEntries && target.isNotEmpty) {
        String? oldestKey;
        DateTime? oldestTime;
        for (final entry in target.entries) {
          if (oldestTime == null ||
              entry.value.timestamp.isBefore(oldestTime)) {
            oldestKey = entry.key;
            oldestTime = entry.value.timestamp;
          }
        }
        if (oldestKey == null) break;
        target.remove(oldestKey);
      }
    }
    target[key] = CacheEntry(data: data, timestamp: DateTime.now());
  }

  void clearCache() {
    _cache.clear();
    _jikanCache.clear();
    _jikanCooldownUntil = null;
    _safeNotifyListeners();
  }

  int get cacheSize => _cache.length;
  int get jikanCacheSize => _jikanCache.length;

  /// Serialized payload size, not total VM memory or image/disk cache.
  int get cachePayloadBytes =>
      _cache.values.fold(0, (sum, entry) => sum + entry.payloadBytes);
  int get cacheHits => _cacheHits;
  int get networkRequestsThisSession => _networkRequestsThisSession;

  Stream<TaskUpdate> get downloadUpdates => kIsWeb
      ? const Stream<TaskUpdate>.empty()
      : _downloadUpdatesController.stream;

  Future<void> initializeDownloads() {
    if (_downloadsInitialized) return Future.value();
    if (kIsWeb) {
      return Future.error(
        const AnimeApiException(
          'Download Manager tersedia pada aplikasi Android, bukan Flutter Web.',
        ),
      );
    }
    return _downloadInitialization ??= _initializeDownloads().catchError((
      Object error,
      StackTrace stack,
    ) {
      _downloadInitialization = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<void> _initializeDownloads() async {
    if (usesAbDownloads) {
      _abUpdateSubscription ??= _abDownloads.updates.listen(
        (update) {
          _downloadUpdatesController.add(update);
          if (update is TaskStatusUpdate &&
              update.status == TaskStatus.complete) {
            unawaited(_handleCompletedDownload(update));
          }
        },
        onError: (Object error, StackTrace stack) {
          _downloadUpdatesController.addError(error, stack);
        },
      );
      await _abDownloads.initialize();
    }
    _downloadUpdateSubscription ??= FileDownloader().updates.listen(
      (update) {
        _downloadUpdatesController.add(update);
        if (update is TaskStatusUpdate &&
            update.status == TaskStatus.complete &&
            update.task is DownloadTask) {
          unawaited(_handleCompletedDownload(update));
        }
      },
      onError: (Object error, StackTrace stack) {
        _downloadUpdatesController.addError(error, stack);
      },
    );
    await _applyDownloadPolicy();
    FileDownloader().configureNotificationForGroup(
      downloadGroup,
      running: const TaskNotification(
        'Mengunduh {displayName}',
        '{progress} • {networkSpeed} • tersisa {timeRemaining}',
      ),
      complete: const TaskNotification(
        'Download selesai',
        '{displayName} siap dibuka',
      ),
      error: const TaskNotification(
        'Download gagal',
        'Tidak dapat mengunduh {displayName}',
      ),
      paused: const TaskNotification(
        'Download dijeda',
        '{displayName} • {progress}',
      ),
      canceled: const TaskNotification('Download dibatalkan', '{displayName}'),
      progressBar: true,
      tapOpensFile: false,
    );
    try {
      await FileDownloader().start(
        autoCleanDatabase: !usesAbDownloads,
        doRescheduleKilledTasks: !usesAbDownloads,
      );
      final completedRecords = await FileDownloader().database.allRecords(
        group: downloadGroup,
      );
      if (usesAbDownloads) {
        for (final record in completedRecords) {
          if (record.task is DownloadTask &&
              (record.status == TaskStatus.running ||
                  record.status == TaskStatus.enqueued)) {
            await FileDownloader().pause(record.task as DownloadTask);
          }
        }
        completedRecords.addAll(await _abDownloads.records());
      }
      for (final record in completedRecords) {
        if (record.status == TaskStatus.complete &&
            record.task is DownloadTask) {
          final storedError = _storage.getDownloadValidationError(
            record.task.taskId,
          );
          if (storedError != null) {
            _downloadContentErrors[record.task.taskId] = storedError;
          } else if (!_validatingDownloads.contains(record.task.taskId)) {
            unawaited(_publishCompletedDownload(record.task as DownloadTask));
          }
        }
      }
      _downloadsInitialized = true;
    } catch (_) {
      _downloadInitialization = null;
      rethrow;
    }
  }

  Future<void> _applyDownloadPolicy() async {
    if (kIsWeb) return;
    final concurrent = _storage.getDownloadConcurrency();
    if (usesAbDownloads) {
      await _abDownloads.configure(
        concurrent,
        _storage.getMinimumFreeSpaceMb(),
        _storage.getDownloadRetries(),
      );
      return;
    }
    await FileDownloader().configure(
      globalConfig: [
        (Config.holdingQueue, (concurrent, 1, concurrent)),
        (Config.checkAvailableSpace, _storage.getMinimumFreeSpaceMb()),
      ],
    );
  }

  /// Re-applies local queue and storage limits without touching the anime API.
  Future<void> configureDownloadPolicy() => _applyDownloadPolicy();

  Future<void> _handleCompletedDownload(TaskStatusUpdate update) async {
    final task = update.task;
    if (task is! DownloadTask || !_validatingDownloads.add(task.taskId)) {
      return;
    }
    try {
      final validationError = downloadResponseValidationError(
        mimeType: update.mimeType,
        responseHeaders: update.responseHeaders,
      );
      if (validationError != null) {
        _downloadContentErrors[task.taskId] = validationError;
        try {
          await _storage.saveDownloadValidationError(
            task.taskId,
            validationError,
          );
        } catch (_) {
          // State memori tetap mencegah file HTML dipublikasikan pada sesi ini.
        }
        return;
      }
      _downloadContentErrors.remove(task.taskId);
      try {
        await _storage.removeDownloadValidationError(task.taskId);
      } catch (_) {
        // Kegagalan membersihkan metadata lama tidak boleh menahan file valid.
      }
    } finally {
      _validatingDownloads.remove(task.taskId);
      _safeNotifyListeners();
    }
    await _publishCompletedDownload(task);
  }

  Future<void> _publishCompletedDownload(DownloadTask task) async {
    if (_storage.getDownloadPublicPath(task.taskId) != null ||
        _validatingDownloads.contains(task.taskId) ||
        downloadContentError(task) != null ||
        !_publishingDownloads.add(task.taskId)) {
      return;
    }
    try {
      _downloadPublishErrors.remove(task.taskId);
      final path = await FileDownloader().moveToSharedStorage(
        task,
        SharedStorage.downloads,
        directory: 'AnimeTube',
      );
      if (path != null && path.isNotEmpty) {
        await _storage.saveDownloadPublicPath(task.taskId, path);
      } else {
        _downloadPublishErrors[task.taskId] =
            'File belum dapat dipindahkan ke Download/AnimeTube.';
      }
    } catch (_) {
      _downloadPublishErrors[task.taskId] =
          'Gagal memindahkan file ke Download/AnimeTube.';
    } finally {
      _publishingDownloads.remove(task.taskId);
      _safeNotifyListeners();
    }
  }

  bool isPublishingDownload(Task task) =>
      _publishingDownloads.contains(task.taskId);

  String? downloadPublishError(Task task) =>
      downloadContentError(task) ?? _downloadPublishErrors[task.taskId];

  String? downloadContentError(Task task) =>
      _downloadContentErrors[task.taskId] ??
      _storage.getDownloadValidationError(task.taskId);

  Future<bool> publishDownload(Task task) async {
    if (task is! DownloadTask || downloadContentError(task) != null) {
      return false;
    }
    await _publishCompletedDownload(task);
    return _storage.getDownloadPublicPath(task.taskId) != null;
  }

  Future<List<TaskRecord>> getDownloadRecords() async {
    await initializeDownloads();
    final records = await FileDownloader().database.allRecords(
      group: downloadGroup,
    );
    if (usesAbDownloads) records.addAll(await _abDownloads.records());
    records.sort((a, b) => b.task.creationTime.compareTo(a.task.creationTime));
    return records;
  }

  Future<bool> enqueueMediaDownload({
    required String url,
    required String title,
    required String quality,
    required String provider,
    required String episodeId,
    String? referer,
    String? poster,
    bool batchDownload = false,
    String? fileExtensionHint,
    String? downloadVariant,
  }) async {
    if (kIsWeb) {
      throw const AnimeApiException(
        'Gunakan APK Android untuk download di dalam aplikasi.',
      );
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasScheme ||
        !{'http', 'https'}.contains(uri.scheme)) {
      throw const AnimeApiException('Tautan download tidak valid.');
    }
    if (uri.path.toLowerCase().endsWith('.m3u8')) {
      throw const AnimeApiException(
        'Server ini memberi playlist HLS, bukan file video langsung. Gunakan browser atau salin tautan untuk downloader yang mendukung HLS.',
      );
    }
    final variant = batchDownload ? (downloadVariant ?? url) : '';
    final downloadKey = '$provider::$episodeId::$quality::$variant';
    if (!_enqueueingDownloads.add(downloadKey)) {
      throw const AnimeApiException(
        'Episode dan kualitas ini sudah ada di antrean download.',
      );
    }
    try {
      await initializeDownloads();
      await _applyDownloadPolicy();
      final existingRecords = await FileDownloader().database.allRecords(
        group: downloadGroup,
      );
      if (usesAbDownloads) existingRecords.addAll(await _abDownloads.records());
      final duplicate = existingRecords.any((record) {
        if (record.status.isFinalState) return false;
        try {
          final metadata = Map<String, dynamic>.from(
            json.decode(record.task.metaData) as Map,
          );
          return metadata['provider']?.toString() == provider &&
              metadata['episodeId']?.toString() == episodeId &&
              metadata['quality']?.toString() == quality &&
              (metadata['downloadVariant']?.toString() ?? '') == variant;
        } catch (_) {
          return false;
        }
      });
      if (duplicate) {
        throw const AnimeApiException(
          'Episode dan kualitas ini sudah ada di antrean download.',
        );
      }
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final permissions = FileDownloader().permissions;
        final status = await permissions.status(PermissionType.notifications);
        if (status != PermissionStatus.granted) {
          await permissions.request(PermissionType.notifications);
        }
        if (defaultTargetPlatform == TargetPlatform.android) {
          final storageStatus = await permissions.status(
            PermissionType.androidSharedStorage,
          );
          if (storageStatus != PermissionStatus.granted) {
            final requested = await permissions.request(
              PermissionType.androidSharedStorage,
            );
            if (requested != PermissionStatus.granted) {
              throw const AnimeApiException(
                'Izin penyimpanan diperlukan untuk folder Download/AnimeTube.',
              );
            }
          }
        }
      }

      final extension = downloadExtension(
        url,
        batch: batchDownload,
        hint: fileExtensionHint,
      );
      final safeTitle = title
          .replaceAll(RegExp(r'[^a-zA-Z0-9 _.-]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');
      final safeQuality = quality.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
      final filename =
          '${safeTitle.isEmpty ? 'AnimeTube' : safeTitle}_${safeQuality.isEmpty ? 'video' : safeQuality}_${DateTime.now().millisecondsSinceEpoch}$extension';
      final refererUri = referer == null ? null : Uri.tryParse(referer);
      final task = DownloadTask(
        taskId: usesAbDownloads
            ? 'ab_${DateTime.now().microsecondsSinceEpoch}'
            : null,
        url: url,
        filename: filename,
        directory: 'AnimeTube',
        baseDirectory: BaseDirectory.applicationDocuments,
        group: downloadGroup,
        updates: Updates.statusAndProgress,
        allowPause: true,
        requiresWiFi: _storage.getWifiOnlyDownloads(),
        retries: _storage.getDownloadRetries(),
        displayName: title,
        metaData: json.encode({
          'title': title,
          'quality': quality,
          'provider': provider,
          'episodeId': episodeId,
          'poster': poster ?? '',
          'sourceHost': uri.host,
          'downloadKind': batchDownload ? 'batch' : 'video',
          'downloadVariant': variant,
        }),
        headers: {
          'User-Agent': 'Mozilla/5.0 (AnimeTube/1.0)',
          if (refererUri != null &&
              const {'http', 'https'}.contains(refererUri.scheme))
            'Referer': refererUri.toString(),
        },
      );
      return await (usesAbDownloads
          ? _abDownloads.enqueue(task)
          : FileDownloader().enqueue(task));
    } finally {
      _enqueueingDownloads.remove(downloadKey);
    }
  }

  Future<bool> pauseDownload(Task task) => AbDownloadService.owns(task)
      ? _abDownloads.action('pause', task.taskId)
      : task is DownloadTask
      ? FileDownloader().pause(task)
      : Future.value(false);

  Future<bool> resumeDownload(Task task) => AbDownloadService.owns(task)
      ? _abDownloads.action('resume', task.taskId)
      : needsDownloadMigration(task)
      ? Future.error(
          const AnimeApiException(
            'Unduhan lama perlu dimulai ulang melalui konfirmasi migrasi AB.',
          ),
        )
      : task is DownloadTask
      ? FileDownloader().resume(task)
      : Future.value(false);

  Future<int> pauseAllDownloads() async {
    await initializeDownloads();
    final records = await getDownloadRecords();
    var paused = 0;
    for (final record in records) {
      if ((record.status == TaskStatus.running ||
              record.status == TaskStatus.enqueued) &&
          record.task is DownloadTask) {
        if (await pauseDownload(record.task)) {
          paused++;
        }
      }
    }
    return paused;
  }

  Future<int> resumeAllDownloads() async {
    await initializeDownloads();
    final records = await getDownloadRecords();
    var resumed = 0;
    for (final record in records) {
      if (record.status == TaskStatus.paused &&
          record.task is DownloadTask &&
          !needsDownloadMigration(record.task)) {
        if (await resumeDownload(record.task)) {
          resumed++;
        }
      }
    }
    return resumed;
  }

  Future<bool> retryDownload(
    Task task, {
    bool confirmLegacyRestart = false,
  }) async {
    if (task is! DownloadTask) return false;
    if (needsDownloadMigration(task) && !confirmLegacyRestart) {
      throw const AnimeApiException(
        'Konfirmasi mulai ulang unduhan lama diperlukan.',
      );
    }
    final retryKey = 'retry::${task.taskId}';
    if (!_enqueueingDownloads.add(retryKey)) return false;
    try {
      await initializeDownloads();
      if (needsDownloadMigration(task)) {
        final records = await getDownloadRecords();
        final unfinished = records.any(
          (record) =>
              record.taskId == task.taskId && !record.status.isFinalState,
        );
        final active = records.any(
          (record) =>
              record.taskId == task.taskId &&
              !record.status.isFinalState &&
              record.status != TaskStatus.paused,
        );
        // Explicit migration consent also permits cleanup of legacy partial data.
        final stopped = !unfinished || await FileDownloader().cancel(task);
        if (active && !stopped) {
          throw const AnimeApiException(
            'Unduhan lama belum dapat dihentikan. Coba lagi.',
          );
        }
      }
      final dotIndex = task.filename.lastIndexOf('.');
      final suffix = '_retry_${DateTime.now().millisecondsSinceEpoch}';
      final filename = dotIndex > 0
          ? '${task.filename.substring(0, dotIndex)}$suffix${task.filename.substring(dotIndex)}'
          : '${task.filename}$suffix';
      final retryTask = DownloadTask(
        taskId: usesAbDownloads
            ? 'ab_${DateTime.now().microsecondsSinceEpoch}'
            : null,
        url: task.url,
        filename: filename,
        headers: task.headers,
        httpRequestMethod: task.httpRequestMethod,
        post: task.post,
        directory: task.directory,
        baseDirectory: task.baseDirectory,
        group: task.group,
        updates: task.updates,
        requiresWiFi: task.requiresWiFi,
        retries: task.retries,
        allowPause: task.allowPause,
        priority: task.priority,
        metaData: task.metaData,
        displayName: task.displayName,
        options: task.options,
      );
      final enqueued = await (usesAbDownloads
          ? _abDownloads.enqueue(retryTask)
          : FileDownloader().enqueue(retryTask));
      if (enqueued) {
        if (downloadContentError(task) != null) {
          await deleteDownloadedFile(task);
        } else {
          await removeDownloadRecord(task.taskId);
        }
      }
      return enqueued;
    } finally {
      _enqueueingDownloads.remove(retryKey);
    }
  }

  Future<bool> cancelDownload(Task task) => AbDownloadService.owns(task)
      ? _abDownloads.action('cancel', task.taskId)
      : FileDownloader().cancel(task);

  Future<bool> openDownload(Task task) {
    if (downloadContentError(task) != null) return Future.value(false);
    final publicPath = _storage.getDownloadPublicPath(task.taskId);
    return publicPath == null
        ? FileDownloader().openFile(task: task)
        : FileDownloader().openFile(filePath: publicPath);
  }

  String? downloadPublicPath(Task task) =>
      _storage.getDownloadPublicPath(task.taskId);

  Future<void> removeDownloadRecord(String taskId) async {
    if (taskId.startsWith('ab_')) {
      if (!await _abDownloads.action('remove', taskId)) {
        throw const AnimeApiException('Record AB belum dapat dihapus.');
      }
    }
    _downloadPublishErrors.remove(taskId);
    _downloadContentErrors.remove(taskId);
    await _storage.removeDownloadPublicPath(taskId);
    await _storage.removeDownloadValidationError(taskId);
    await FileDownloader().database.deleteRecordWithId(taskId);
  }

  Future<bool> deleteDownloadedFile(Task task) async {
    if (task is! DownloadTask) return false;
    final publicPath = _storage.getDownloadPublicPath(task.taskId);
    final filePath = publicPath ?? await task.filePath();
    final parsed = Uri.tryParse(filePath);
    final fileUri = parsed != null && parsed.hasScheme
        ? parsed
        : Uri.file(filePath);
    final deleted = await FileDownloader().uri.deleteFile(fileUri);
    if (deleted) await removeDownloadRecord(task.taskId);
    return deleted;
  }

  Future<int> deleteWatchedDownloads({
    required String provider,
    required String episodeId,
  }) async {
    if (kIsWeb || !_storage.getAutoDeleteWatchedDownloads()) return 0;
    final records = await getDownloadRecords();
    var removed = 0;
    for (final record in records) {
      if (record.status != TaskStatus.complete) continue;
      try {
        final metadata = Map<String, dynamic>.from(
          json.decode(record.task.metaData) as Map,
        );
        if (!isPlayableDownload(record.task.filename, metadata)) continue;
        if (metadata['provider']?.toString() == provider &&
            metadata['episodeId']?.toString() == episodeId &&
            await deleteDownloadedFile(record.task)) {
          removed++;
        }
      } catch (_) {
        // Metadata lama/rusak dilewati agar file lain tetap aman.
      }
    }
    return removed;
  }

  Future<int> cleanupWatchedDownloads() async {
    if (kIsWeb) return 0;
    final watchedKeys = _storage
        .getHistory()
        .where((item) => item.isCompleted)
        .map((item) => '${item.provider}::${item.episodeId}')
        .toSet();
    if (watchedKeys.isEmpty) return 0;
    final records = await getDownloadRecords();
    var removed = 0;
    for (final record in records) {
      if (record.status != TaskStatus.complete) continue;
      try {
        final metadata = Map<String, dynamic>.from(
          json.decode(record.task.metaData) as Map,
        );
        final key =
            '${metadata['provider'] ?? ''}::${metadata['episodeId'] ?? ''}';
        if (!isPlayableDownload(record.task.filename, metadata)) continue;
        if (watchedKeys.contains(key) &&
            await deleteDownloadedFile(record.task)) {
          removed++;
        }
      } catch (_) {
        // Entry lama yang tidak punya metadata provider/episode dilewati.
      }
    }
    return removed;
  }

  Future<AnimeDetail> getDetailForProvider(
    String animeId, {
    required String provider,
    bool forceRefresh = false,
  }) async {
    try {
      final detail = switch (provider) {
        'samehadaku' => await getSamehadakuDetail(
          animeId,
          forceRefresh: forceRefresh,
        ),
        'donghua' => await getDonghuaDetail(
          animeId,
          forceRefresh: forceRefresh,
        ),
        'otakudesu' => await getAnimeDetail(
          animeId,
          provider: provider,
          forceRefresh: forceRefresh,
        ),
        _ => await _getGenericProviderDetail(
          animeId,
          provider: provider,
          forceRefresh: forceRefresh,
        ),
      };
      try {
        await _storage.saveDetailSnapshot(detail);
      } catch (_) {
        // Cache failure must not discard a successfully loaded provider response.
      }
      return detail;
    } catch (_) {
      final snapshot = _storage.getDetailSnapshot(provider, animeId);
      if (snapshot != null && !forceRefresh) return snapshot;
      rethrow;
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
        if (provider == 'otakudesu') {
          return getEpisodeStream(
            episodeId,
            provider: provider,
            forceRefresh: forceRefresh,
          );
        }
        return _getGenericProviderEpisode(
          episodeId,
          provider: provider,
          forceRefresh: forceRefresh,
        );
    }
  }

  Future<Map<String, List<AnimeItem>>> getHomeForProvider(
    String provider, {
    int page = 1,
    bool forceRefresh = false,
  }) async {
    if (page > 1 && !AnimeProviders.byId(provider).supportsHomePagination) {
      return const {
        'primary': <AnimeItem>[],
        'secondary': <AnimeItem>[],
        'featured': <AnimeItem>[],
      };
    }
    if (provider == 'otakudesu') {
      final result = await getOtakudesuHome(forceRefresh: forceRefresh);
      final primary = (result['ongoing'] as List<AnimeItem>?) ?? [];
      final secondary = (result['completed'] as List<AnimeItem>?) ?? [];
      return {
        'primary': primary,
        'secondary': secondary,
        'featured': primary.take(5).toList(),
      };
    }
    if (provider == 'samehadaku') {
      final result = await getSamehadakuHome(forceRefresh: forceRefresh);
      return {
        'primary': (result['recent'] as List<AnimeItem>?) ?? [],
        'secondary': (result['movie'] as List<AnimeItem>?) ?? [],
        'featured': (result['top10'] as List<AnimeItem>?) ?? [],
      };
    }
    if (provider == 'donghua') {
      final result = await getDonghuaHome(
        page: page,
        forceRefresh: forceRefresh,
      );
      return {
        'primary': result,
        'secondary': const [],
        'featured': result.take(5).toList(),
      };
    }

    final config = _selectableProvider(provider);
    final path = config.homePath(page: page);
    if (path == null) {
      throw AnimeApiException('${config.name} tidak menyediakan halaman home.');
    }
    final json = await _fetchJson(path, forceRefresh: forceRefresh);
    return parseProviderHomeResponse(json, provider: provider);
  }

  AnimeProviderConfig _selectableProvider(String provider) {
    final config = AnimeProviders.byId(provider);
    if (!config.selectable) {
      throw AnimeApiException(
        config.unavailableReason ?? '${config.name} belum dapat digunakan.',
      );
    }
    return config;
  }

  @visibleForTesting
  Map<String, List<AnimeItem>> parseProviderHomeResponse(
    dynamic json, {
    required String provider,
  }) {
    final sections = <String, List<AnimeItem>>{
      'primary': [],
      'secondary': [],
      'featured': [],
    };
    final seen = <String>{};
    final knownDirectEpisodes = <String>{};

    void collectDirectEpisodes(dynamic value, String label, int depth) {
      if (provider != 'nekopoi' || depth > 4) return;
      if (value is List) {
        final isEpisodeSection =
            label.contains('latest_episode') ||
            label.contains('latest_hentai') ||
            label.contains('latest_jav');
        if (!isEpisodeSection) return;
        for (final rawItem in value) {
          final itemMap = _asStringMap(rawItem);
          if (itemMap == null) continue;
          final slug = itemMap['slug']?.toString().trim() ?? '';
          final seriesSlug = itemMap['series_slug']?.toString().trim() ?? '';
          if (slug.isNotEmpty && seriesSlug.isEmpty) {
            knownDirectEpisodes.add(slug);
          }
        }
        return;
      }
      final map = _asStringMap(value);
      if (map == null) return;
      for (final entry in map.entries) {
        collectDirectEpisodes(entry.value, entry.key.toLowerCase(), depth + 1);
      }
    }

    void visit(dynamic value, String label, int depth) {
      if (depth > 4) return;
      if (value is List) {
        final parsed = <AnimeItem>[];
        for (final rawItem in value) {
          final itemMap = _asStringMap(rawItem);
          if (itemMap == null ||
              !_looksLikeAnime(itemMap) ||
              !_supportsProviderItem(provider, itemMap)) {
            continue;
          }
          final normalized = _normalizeProviderAnimeMap(
            provider,
            itemMap,
            sectionLabel: label,
          );
          final originalSlug = itemMap['slug']?.toString().trim() ?? '';
          if (knownDirectEpisodes.contains(originalSlug)) {
            normalized['slug'] = originalSlug;
            normalized['directEpisodeId'] = originalSlug;
          }
          final item = AnimeItem.fromJson(normalized, provider: provider);
          if (item.animeId.isEmpty) continue;
          final key = '${item.provider}::${item.animeId}';
          if (seen.add(key)) parsed.add(item);
        }
        if (parsed.isNotEmpty) {
          sections[_homeSectionFor(label)]!.addAll(parsed);
        }
        return;
      }
      final map = _asStringMap(value);
      if (map == null) return;
      for (final entry in map.entries) {
        visit(entry.value, entry.key.toLowerCase(), depth + 1);
      }
    }

    collectDirectEpisodes(json, 'primary', 0);
    visit(json, 'primary', 0);
    final all = [
      ...sections['primary']!,
      ...sections['secondary']!,
      ...sections['featured']!,
    ];
    if (all.isEmpty) {
      throw const AnimeApiException(
        'Format halaman sumber ini belum dikenali.',
      );
    }
    if (sections['primary']!.isEmpty) {
      sections['primary'] = all;
    }
    if (sections['featured']!.isEmpty) {
      sections['featured'] = sections['primary']!.take(5).toList();
    }
    return sections;
  }

  @visibleForTesting
  List<AnimeItem> parseProviderAnimeList(
    dynamic json, {
    required String provider,
    String? sectionLabel,
  }) {
    final result = <AnimeItem>[];
    final seen = <String>{};

    void visit(dynamic value, int depth) {
      if (depth > 4) return;
      if (value is List) {
        for (final rawItem in value) {
          final itemMap = _asStringMap(rawItem);
          if (itemMap == null ||
              !_looksLikeAnime(itemMap) ||
              !_supportsProviderItem(provider, itemMap)) {
            continue;
          }
          final item = AnimeItem.fromJson(
            _normalizeProviderAnimeMap(
              provider,
              itemMap,
              sectionLabel: sectionLabel,
            ),
            provider: provider,
          );
          if (item.animeId.isEmpty) continue;
          if (seen.add('${item.provider}::${item.animeId}')) result.add(item);
        }
        return;
      }
      final map = _asStringMap(value);
      if (map == null) return;
      for (final nested in map.values) {
        visit(nested, depth + 1);
      }
    }

    visit(json, 0);
    return result;
  }

  Future<AnimeDetail> _getGenericProviderDetail(
    String animeId, {
    required String provider,
    bool forceRefresh = false,
  }) async {
    final config = _selectableProvider(provider);
    final path = config.detailPath(animeId);
    if (path == null) {
      throw AnimeApiException('${config.name} tidak menyediakan detail anime.');
    }
    final json = await _fetchJson(path, forceRefresh: forceRefresh);
    return parseGenericDetailResponse(
      json,
      animeId: animeId,
      provider: provider,
    );
  }

  @visibleForTesting
  AnimeDetail parseGenericDetailResponse(
    dynamic json, {
    required String animeId,
    required String provider,
  }) {
    final root = _asStringMap(json);
    if (root == null) {
      throw const AnimeApiException('Format detail anime tidak dikenali.');
    }
    final payload =
        _asStringMap(root['data']) ?? _asStringMap(root['detail']) ?? root;
    final normalized = Map<String, dynamic>.from(payload);

    if (AnimeProviders.byId(provider).downloadOnly) {
      if (payload['title'] is! String ||
          (payload['title'] as String).trim().isEmpty) {
        throw const AnimeApiException(
          'Detail batch belum tersedia dari sumber.',
        );
      }
      final info = _asStringMap(payload['info']) ?? const <String, dynamic>{};
      normalized.addAll({
        'japaneseTitle': info['japanese'],
        'producers': info['producers'],
        'type': info['type'],
        'status': info['status'],
        'totalEpisodes': info['total_episode'],
        'score': info['score'],
        'duration': info['duration'],
        'releaseDate': info['released'],
        'episodeList': <dynamic>[],
        'batchDownloads': <Map<String, dynamic>>[
          if (payload['download_links'] is List)
            for (final group in payload['download_links'] as List)
              if (group is Map && group['links'] is List)
                for (final link in group['links'] as List)
                  if (link is Map)
                    {
                      'group': group['resolution'] ?? 'Batch',
                      'host': link['host'],
                      'url': link['url'],
                    },
        ],
      });
    }

    normalized['poster'] ??= normalized['image'];
    normalized['poster'] ??= normalized['thumbnail'];
    normalized['japaneseTitle'] ??=
        normalized['alter_title'] ??
        normalized['synonym'] ??
        normalized['japan_name'];
    normalized['producers'] ??= normalized['producer'];
    normalized['score'] ??= normalized['rating'];
    normalized['releaseDate'] ??=
        normalized['aired'] ?? _readInfoValue(normalized['info'], ['aired']);
    normalized['type'] ??= _readInfoValue(normalized['info'], ['type', 'tipe']);
    normalized['status'] ??= _readInfoValue(normalized['info'], ['status']);
    normalized['duration'] ??= _readInfoValue(normalized['info'], [
      'duration',
      'durasi',
    ]);
    normalized['studio'] ??= _readInfoValue(normalized['info'], ['studio']);

    final rawGenres = normalized['genreList'] ?? normalized['genres'];
    if (rawGenres is List) {
      normalized['genreList'] = rawGenres.map((genre) {
        final map = _asStringMap(genre);
        if (map == null) return genre;
        return {'title': map['title'] ?? map['name'] ?? ''};
      }).toList();
    }

    final rawEpisodes =
        normalized['episodeList'] ??
        normalized['episode_list'] ??
        normalized['episodes'];
    if (rawEpisodes is List) {
      normalized['episodeList'] = rawEpisodes.map((episode) {
        final map = _asStringMap(episode);
        if (map == null) return episode;
        return {
          ...map,
          'title':
              map['title'] ??
              map['eps_title'] ??
              map['episode_title'] ??
              map['name'] ??
              'Episode',
          'slug':
              map['slug'] ??
              map['eps_slug'] ??
              map['episode_slug'] ??
              map['episodeId'] ??
              map['id'],
          'eps': map['eps'] ?? map['episode'] ?? map['num'],
          'href': map['href'] ?? map['url'] ?? map['link'],
        };
      }).toList();
      if (normalized['episodes'] is List &&
          normalized['totalEpisodes'] == null) {
        final count = rawEpisodes.length;
        if (count > 0) normalized['totalEpisodes'] = '$count';
      }
    }

    final rawRecommendations =
        normalized['recommendedAnimeList'] ?? normalized['recommendations'];
    if (rawRecommendations is List) {
      normalized['recommendedAnimeList'] = rawRecommendations;
    }

    return AnimeDetail.fromJson(normalized, animeId, provider: provider);
  }

  Future<EpisodeStreamData> _getGenericProviderEpisode(
    String episodeId, {
    required String provider,
    bool forceRefresh = false,
  }) async {
    final config = _selectableProvider(provider);
    final path = config.episodePath(episodeId);
    if (path == null) {
      throw AnimeApiException(
        '${config.name} tidak menyediakan stream episode.',
      );
    }
    final json = await _fetchJson(path, forceRefresh: forceRefresh);
    return parseGenericEpisodeResponse(
      json,
      episodeId: episodeId,
      provider: provider,
    );
  }

  @visibleForTesting
  EpisodeStreamData parseGenericEpisodeResponse(
    dynamic json, {
    required String episodeId,
    required String provider,
  }) {
    final root = _asStringMap(json);
    if (root == null) {
      throw const AnimeApiException('Format stream episode tidak dikenali.');
    }
    final payload = _asStringMap(root['data']) ?? root;
    final rawStreams =
        payload['streams'] ??
        payload['stream_links'] ??
        payload['mirrors'] ??
        payload['servers'];
    final serverList = <Map<String, dynamic>>[];
    final downloadQualities = <Map<String, dynamic>>[];

    if (rawStreams is List) {
      for (final rawStream in rawStreams) {
        final stream = _asStringMap(rawStream);
        if (stream == null) continue;
        final title =
            stream['name'] ??
            stream['server'] ??
            stream['resolution'] ??
            'Server';
        final rawUrl = stream['url'] ?? stream['embed'];
        final rawServerId = stream['serverId'] ?? stream['data'];
        final url = rawUrl?.toString();
        serverList.add({
          'title': title.toString(),
          'serverId': rawServerId is Map
              ? jsonEncode(rawServerId)
              : rawServerId?.toString() ?? '',
          if (url != null && url.isNotEmpty) 'url': url,
        });
      }
    }

    final rawDownloads = payload['downloads'];
    if (rawDownloads is List) {
      for (final rawGroup in rawDownloads) {
        final group = _asStringMap(rawGroup);
        if (group == null || group['links'] is! List) continue;
        final downloadServers = <Map<String, dynamic>>[];
        for (final rawLink in group['links'] as List) {
          final link = _asStringMap(rawLink);
          final url = link?['url']?.toString();
          if (link == null || url == null || url.isEmpty) continue;
          downloadServers.add({
            'title': link['host']?.toString() ?? 'Download',
            'serverId': '',
            'url': url,
          });
        }
        if (downloadServers.isNotEmpty) {
          downloadQualities.add({
            'title': group['quality']?.toString() ?? 'Download',
            'serverList': downloadServers,
          });
        }
      }
    }

    final defaultUrl =
        payload['defaultStreamingUrl']?.toString() ??
        payload['default_iframe']?.toString() ??
        payload['streamUrl']?.toString() ??
        payload['stream_url']?.toString() ??
        serverList
            .map((server) => server['url']?.toString())
            .whereType<String>()
            .firstOrNull;

    if (serverList.isEmpty && defaultUrl != null && defaultUrl.isNotEmpty) {
      serverList.add({'title': 'Default', 'serverId': '', 'url': defaultUrl});
    }

    final rawEpisodes = payload['episodeList'] ?? payload['all_episodes'];
    final normalizedEpisodes = rawEpisodes is List
        ? rawEpisodes.map((episode) {
            final map = _asStringMap(episode);
            if (map == null) return episode;
            return {
              ...map,
              'title':
                  map['title'] ??
                  map['eps_title'] ??
                  map['episode_title'] ??
                  map['name'] ??
                  'Episode',
              'slug':
                  map['slug'] ??
                  map['eps_slug'] ??
                  map['episode_slug'] ??
                  map['episodeId'] ??
                  map['id'],
              'href': map['href'] ?? map['url'] ?? map['link'],
            };
          }).toList()
        : const <dynamic>[];

    final normalized = <String, dynamic>{
      'title':
          payload['title'] ??
          payload['episode_title'] ??
          root['title'] ??
          root['episode_title'] ??
          'Episode Streaming',
      'defaultStreamingUrl': defaultUrl,
      'episodeList': normalizedEpisodes,
      if (serverList.isNotEmpty)
        'server': {
          'qualities': [
            {'title': 'Streaming', 'serverList': serverList},
          ],
        },
      if (downloadQualities.isNotEmpty)
        'downloadServer': {'qualities': downloadQualities},
    };

    return EpisodeStreamData.fromJson(
      normalized,
      episodeId,
      provider: provider,
    );
  }

  Map<String, dynamic>? _asStringMap(dynamic value) {
    if (value is! Map) return null;
    return value.map((key, item) => MapEntry(key.toString(), item));
  }

  bool _looksLikeAnime(Map<String, dynamic> map) {
    final hasTitle = map['title'] != null || map['name'] != null;
    final hasIdentity =
        map['animeId'] != null ||
        map['slug'] != null ||
        map['id'] != null ||
        map['url'] != null ||
        map['href'] != null;
    return hasTitle && hasIdentity;
  }

  bool _supportsProviderItem(String provider, Map<String, dynamic> map) {
    if (provider != 'winbu') return true;
    final type = map['type']?.toString().trim().toLowerCase();
    return type == null || type.isEmpty || type == 'anime' || type == 'donghua';
  }

  Map<String, dynamic> _normalizeProviderAnimeMap(
    String provider,
    Map<String, dynamic> map, {
    String? sectionLabel,
  }) {
    const episodeFeedProviders = {
      'anoboy',
      'oploverz',
      'stream',
      'animekuindo',
      'donghub',
      'animekompi',
      'nekopoi',
    };
    if (!episodeFeedProviders.contains(provider)) return map;
    final normalized = Map<String, dynamic>.from(map);
    if (provider == 'nekopoi') {
      final episodeSlug = normalized['slug']?.toString();
      final seriesSlug = normalized['series_slug']?.toString();
      if (seriesSlug != null && seriesSlug.isNotEmpty) {
        normalized['slug'] = seriesSlug;
        if (episodeSlug != null && episodeSlug.isNotEmpty) {
          normalized['directEpisodeId'] = episodeSlug;
        }
        return normalized;
      }
      final originalSlug = normalized['slug']?.toString() ?? '';
      final label = sectionLabel?.toLowerCase() ?? '';
      final isEpisodeItem =
          label.contains('latest_episode') ||
          label.contains('latest_hentai') ||
          label.contains('latest_jav') ||
          label.contains('3d_hentai') ||
          label.contains('jav_cosplay') ||
          RegExp(r'-episode-\d+', caseSensitive: false).hasMatch(originalSlug);
      if (isEpisodeItem && originalSlug.isNotEmpty) {
        normalized['directEpisodeId'] = originalSlug;
        return normalized;
      }
    }
    final slug = normalized['slug']?.toString();
    if (slug != null) {
      final seriesSlug = slug.replaceFirst(
        RegExp(r'-episode-\d+.*$', caseSensitive: false),
        '',
      );
      normalized['slug'] = seriesSlug;
      if (seriesSlug != slug) normalized['directEpisodeId'] = slug;
    }
    return normalized;
  }

  bool _looksLikeDay(String value) {
    const days = {
      'senin',
      'selasa',
      'rabu',
      'kamis',
      'jumat',
      'jum\'at',
      'sabtu',
      'minggu',
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday',
    };
    return days.contains(value.trim().toLowerCase());
  }

  String _homeSectionFor(String label) {
    if (label.contains('popular') ||
        label.contains('top') ||
        label.contains('hot') ||
        label.contains('slider') ||
        label.contains('featured') ||
        label.contains('recommended')) {
      return 'featured';
    }
    if (label.contains('completed') ||
        label.contains('movie') ||
        label.contains('film') ||
        label.contains('latest_jav')) {
      return 'secondary';
    }
    return 'primary';
  }

  String? _readInfoValue(dynamic info, List<String> labels) {
    final normalizedLabels = labels.map(_normalizeInfoLabel).toSet();
    final infoMap = _asStringMap(info);
    if (infoMap != null) {
      for (final entry in infoMap.entries) {
        if (normalizedLabels.contains(_normalizeInfoLabel(entry.key))) {
          return entry.value?.toString();
        }
      }
    }
    if (info is List) {
      for (final rawEntry in info) {
        final entry = _asStringMap(rawEntry);
        if (entry == null) continue;
        final label = entry['label'] ?? entry['name'] ?? entry['title'];
        if (label != null &&
            normalizedLabels.contains(_normalizeInfoLabel(label.toString()))) {
          return (entry['value'] ?? entry['content'])?.toString();
        }
      }
    }
    return null;
  }

  String _normalizeInfoLabel(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Future<dynamic> _fetchJson(String path, {bool forceRefresh = false}) async {
    final fullUrl = '$baseUrl$path';

    final cached = _cache[fullUrl];
    if (!forceRefresh && cached != null && !cached.isExpired(cacheTtl)) {
      _cacheHits++;
      _safeNotifyListeners();
      if (kDebugMode) {
        print('[API CACHE HIT] ${_providerFromUrl(fullUrl)}');
      }
      return cached.data;
    }

    await _restoreRateLimitState();
    _checkServerCooldown();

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

    final request = _requestQueue.run(() => _performFetch(fullUrl));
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
    // A request queued before a 429 must not bypass the server's pause.
    _checkServerCooldown();
    await _enforceRateLimit();
    _checkServerCooldown();
    _networkRequestsThisSession++;
    final provider = _providerFromUrl(fullUrl);

    if (kDebugMode) {
      print(
        '[API FETCH] $provider ($usedRequestsInWindow/$maxRequestsPerWindow)',
      );
    }

    try {
      final abort = Completer<void>();
      final request =
          http.AbortableRequest(
              'GET',
              Uri.parse(fullUrl),
              abortTrigger: abort.future,
            )
            ..headers.addAll({
              'Accept': 'application/json',
              'User-Agent': 'AnimeViewerApp/1.0',
            });
      final response = await _httpClient
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              if (!abort.isCompleted) abort.complete();
              throw TimeoutException('API request timed out');
            },
          );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = json.decode(utf8.decode(response.bodyBytes));
        if (decoded is! Map<String, dynamic>) {
          throw const AnimeApiException(
            'Format respons server tidak dikenali.',
          );
        }
        _putCacheEntry(
          _cache,
          fullUrl,
          decoded,
          ttl: cacheTtl,
          maxEntries: maxMainCacheEntries,
        );
        await _recordRequestHealth(provider, success: true);
        _safeNotifyListeners();
        return decoded;
      } else if (response.statusCode == 429) {
        final requestedUntil = DateTime.now().add(
          Duration(seconds: retryAfterSeconds(response.headers['retry-after'])),
        );
        if (_serverCooldownUntil == null ||
            requestedUntil.isAfter(_serverCooldownUntil!)) {
          _serverCooldownUntil = requestedUntil;
        }
        final waitSeconds = serverCooldownSeconds;
        _safeNotifyListeners();
        await _storage.saveApiServerCooldown(_serverCooldownUntil);
        throw AnimeApiException(
          'Batas request server tercapai. Coba lagi dalam $waitSeconds detik.',
          retryAfterSeconds: waitSeconds,
        );
      } else {
        throw AnimeApiException(switch (response.statusCode) {
          401 || 403 =>
            'Akses API ditolak. Jangan mengulang request; periksa akses atau hubungi penyedia.',
          404 => 'Konten tidak ditemukan pada provider ini.',
          >= 500 => 'Server provider sedang bermasalah. Coba lagi nanti.',
          _ => 'Permintaan API gagal (HTTP ${response.statusCode}).',
        });
      }
    } catch (e) {
      await _recordRequestHealth(
        provider,
        success: false,
        error: readableError(e),
      );
      if (kDebugMode) {
        print('[API ERROR] $provider: ${readableError(e)}');
      }
      // If we have expired cached data, return it as fallback on network failure
      if (_cache.containsKey(fullUrl)) {
        return _cache[fullUrl]!.data;
      }
      rethrow;
    }
  }

  void _checkServerCooldown() {
    final seconds = serverCooldownSeconds;
    if (seconds > 0) {
      throw AnimeApiException(
        'Server meminta jeda. Coba lagi dalam $seconds detik.',
        retryAfterSeconds: seconds,
      );
    }
  }

  /// Retry-After permits delta seconds or an HTTP-date. Never shorten long pauses.
  @visibleForTesting
  static int retryAfterSeconds(String? header, {DateTime? now}) {
    final value = header?.trim() ?? '';
    final seconds = int.tryParse(value);
    if (seconds != null && seconds >= 0 && seconds <= 31536000) {
      return seconds == 0 ? 1 : seconds;
    }
    try {
      final milliseconds = parseHttpDate(
        value,
      ).difference(now ?? DateTime.now()).inMilliseconds;
      return milliseconds > 0 ? (milliseconds / 1000).ceil() : 1;
    } catch (_) {
      return 60;
    }
  }

  Future<void> _recordRequestHealth(
    String provider, {
    required bool success,
    String? error,
  }) async {
    try {
      await _storage.recordProviderRequest(
        provider,
        success: success,
        error: error,
      );
    } catch (_) {
      // Local diagnostic failure must not turn a successful response into an error.
    }
  }

  String _providerFromUrl(String fullUrl) {
    final path = Uri.tryParse(fullUrl)?.path ?? '';
    for (final provider in AnimeProviders.selectable) {
      if (provider.id == 'otakudesu') continue;
      final marker = '/anime/${provider.id}/';
      if (path.startsWith(marker) ||
          path == marker.substring(0, marker.length - 1)) {
        return provider.id;
      }
    }
    if (path.startsWith('/anime/stream/')) return 'stream';
    return AnimeProviders.fallbackId;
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

  Future<List<ScheduleDay>> getScheduleForProvider(
    String provider, {
    bool forceRefresh = false,
  }) async {
    if (provider == 'otakudesu') {
      return getSchedule(forceRefresh: forceRefresh);
    }
    final config = _selectableProvider(provider);
    final path = config.schedulePath();
    if (path == null) {
      throw AnimeApiException('${config.name} belum menyediakan jadwal.');
    }
    final json = await _fetchJson(path, forceRefresh: forceRefresh);
    return parseProviderScheduleResponse(json, provider: provider);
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

  @visibleForTesting
  List<ScheduleDay> parseProviderScheduleResponse(
    dynamic json, {
    required String provider,
  }) {
    final schedules = <ScheduleDay>[];
    final seenDays = <String>{};

    void addDay(String day, dynamic rawItems) {
      if (rawItems is! List) return;
      final items = rawItems
          .map(_asStringMap)
          .whereType<Map<String, dynamic>>()
          .where(_looksLikeAnime)
          .map((item) => AnimeItem.fromJson(item, provider: provider))
          .where((item) => item.animeId.isNotEmpty)
          .toList();
      if (items.isEmpty || !seenDays.add(day.toLowerCase())) return;
      schedules.add(ScheduleDay(day: day, animeList: items));
    }

    void visit(dynamic value, int depth) {
      if (depth > 4) return;
      if (value is List) {
        for (final rawDay in value) {
          final dayMap = _asStringMap(rawDay);
          if (dayMap == null) continue;
          final day =
              dayMap['day']?.toString() ??
              dayMap['releaseDay']?.toString() ??
              dayMap['name']?.toString();
          final items =
              dayMap['animeList'] ??
              dayMap['anime_list'] ??
              dayMap['anime'] ??
              dayMap['items'];
          if (day != null) addDay(day, items);
        }
        return;
      }
      final map = _asStringMap(value);
      if (map == null) return;
      for (final entry in map.entries) {
        if (entry.value is List && _looksLikeDay(entry.key)) {
          addDay(entry.key, entry.value);
        } else {
          visit(entry.value, depth + 1);
        }
      }
    }

    visit(json, 0);
    if (schedules.isEmpty) {
      throw const AnimeApiException('Format jadwal sumber belum dikenali.');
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
  Future<String?> getServerStreamUrl(
    String serverId, {
    String provider = 'otakudesu',
  }) async {
    try {
      String path;
      if (provider == 'samehadaku') {
        path = '/anime/samehadaku/server/${Uri.encodeComponent(serverId)}';
      } else if (provider == 'winbu') {
        final descriptor = jsonDecode(serverId);
        if (descriptor is! Map) return null;
        final query = Uri(
          queryParameters: descriptor.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ),
        ).query;
        path = '/anime/winbu/server?$query';
      } else {
        path = '/anime/server/${Uri.encodeComponent(serverId)}';
      }
      final response = await _fetchJson(path);
      final data = _asStringMap(response['data']);
      return data?['url']?.toString() ??
          response['embed_url']?.toString() ??
          response['url']?.toString();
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
    final config = _selectableProvider(provider);
    final path = config.searchPath(keyword);
    if (path == null) {
      throw AnimeApiException('${config.name} tidak mendukung pencarian.');
    }
    final json = await _fetchJson(path);
    return parseProviderAnimeList(json, provider: provider);
  }

  /// Fetch all genres
  Future<List<GenreItem>> getGenres({bool forceRefresh = false}) async {
    final json = await _fetchJson('/anime/genre', forceRefresh: forceRefresh);
    return parseGenreResponse(json);
  }

  Future<List<GenreItem>> getGenresForProvider(
    String provider, {
    bool forceRefresh = false,
  }) async {
    if (provider == 'otakudesu') {
      return getGenres(forceRefresh: forceRefresh);
    }
    final config = _selectableProvider(provider);
    final path = config.genresPath();
    if (path == null) {
      throw AnimeApiException('${config.name} belum menyediakan daftar genre.');
    }
    final json = await _fetchJson(path, forceRefresh: forceRefresh);
    return parseProviderGenresResponse(json);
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

  @visibleForTesting
  List<GenreItem> parseProviderGenresResponse(dynamic json) {
    final genres = <GenreItem>[];
    final seen = <String>{};

    void visit(dynamic value, int depth) {
      if (depth > 4) return;
      if (value is List) {
        for (final rawGenre in value) {
          final map = _asStringMap(rawGenre);
          if (map == null) continue;
          final genre = GenreItem.fromJson(map);
          if (genre.title.isEmpty || genre.genreId.isEmpty) continue;
          if (seen.add(genre.genreId.toLowerCase())) genres.add(genre);
        }
        return;
      }
      final map = _asStringMap(value);
      if (map == null) return;
      for (final nested in map.values) {
        visit(nested, depth + 1);
      }
    }

    visit(json, 0);
    if (genres.isEmpty) {
      throw const AnimeApiException('Format genre sumber belum dikenali.');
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

  Future<List<AnimeItem>> getAnimeByGenreForProvider(
    String genreSlug, {
    required String provider,
    int page = 1,
  }) async {
    if (provider == 'otakudesu') {
      return getAnimeByGenre(genreSlug, page: page);
    }
    final config = _selectableProvider(provider);
    final path = config.genrePath(genreSlug, page: page);
    if (path == null) {
      throw AnimeApiException('${config.name} belum mendukung filter genre.');
    }
    final json = await _fetchJson(path);
    return parseProviderAnimeList(json, provider: provider);
  }

  Future<List<AnimeItem>> getBrowseCategoryForProvider(
    AnimeBrowseCategory category, {
    required String provider,
    int page = 1,
    bool forceRefresh = false,
  }) async {
    _selectableProvider(provider);
    final configured = AnimeProviders.browseCategoriesFor(provider).any(
      (item) =>
          item.id == category.id && item.pathTemplate == category.pathTemplate,
    );
    if (!configured) {
      throw const AnimeApiException('Kategori provider tidak dikenali.');
    }
    final json = await _fetchJson(
      category.path(page: page),
      forceRefresh: forceRefresh,
    );
    return parseProviderAnimeList(
      json,
      provider: provider,
      sectionLabel: category.id,
    );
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
    final data = json['data'];
    if (data is Map && data['animeList'] is List) {
      final list = <AnimeItem>[];
      for (final item in data['animeList'] as List) {
        final map = _asStringMap(item);
        if (map != null) list.add(AnimeItem.fromJson(map, provider: 'donghua'));
      }
      return list;
    }
    return parseDonghuaHomeResponse(json);
  }

  @visibleForTesting
  List<AnimeItem> parseDonghuaHomeResponse(dynamic json) {
    final result = <AnimeItem>[];
    final seen = <String>{};

    void addItems(dynamic rawList) {
      if (rawList is! List) return;
      for (final rawItem in rawList) {
        final map = _asStringMap(rawItem);
        if (map == null || !_looksLikeAnime(map)) continue;
        final normalized = Map<String, dynamic>.from(map);
        final currentEp = normalized['current_episode']?.toString().trim();
        if (currentEp != null &&
            currentEp.isNotEmpty &&
            normalized['episodes'] == null) {
          normalized['episodes'] = currentEp.replaceFirst(
            RegExp(r'^ep\.?\s*', caseSensitive: false),
            '',
          );
        }
        final href = normalized['href']?.toString().toLowerCase() ?? '';
        final slug = normalized['slug']?.toString().trim() ?? '';
        if (href.contains('/episode/') && slug.isNotEmpty) {
          normalized['directEpisodeId'] = slug;
          final seriesSlug = slug
              .replaceFirst(
                RegExp(r'-episode-\d+.*$', caseSensitive: false),
                '',
              )
              .trim();
          if (seriesSlug.isNotEmpty && seriesSlug != slug) {
            normalized['slug'] = seriesSlug;
          }
        }
        final item = AnimeItem.fromJson(normalized, provider: 'donghua');
        if (item.animeId.isEmpty) continue;
        if (seen.add('${item.provider}::${item.animeId}')) {
          result.add(item);
        }
      }
    }

    if (json is Map) {
      addItems(json['latest_release']);
      addItems(json['completed_donghua']);
    }
    if (result.isNotEmpty) return result;
    return parseProviderAnimeList(json, provider: 'donghua');
  }

  Future<List<AnimeItem>> searchDonghua(String query, {int page = 1}) async {
    final clean = Uri.encodeComponent(query.trim());
    final json = await _fetchJson('/anime/donghua/search/$clean/$page');
    final data = json['data'];
    if (data is Map && data['animeList'] is List) {
      final list = <AnimeItem>[];
      for (final item in data['animeList'] as List) {
        final map = _asStringMap(item);
        if (map != null) list.add(AnimeItem.fromJson(map, provider: 'donghua'));
      }
      return list;
    }
    return parseProviderAnimeList(json, provider: 'donghua');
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
    return parseDonghuaDetailResponse(json, slug);
  }

  @visibleForTesting
  AnimeDetail parseDonghuaDetailResponse(dynamic json, String slug) {
    final root = _asStringMap(json);
    if (root == null) {
      throw const AnimeApiException('Format detail donghua tidak dikenali.');
    }
    final payload = _asStringMap(root['data']) ?? root;
    final normalized = Map<String, dynamic>.from(payload);
    normalized['japaneseTitle'] ??= normalized['alter_title'];
    normalized['score'] ??= normalized['rating'];
    normalized['totalEpisodes'] ??= normalized['episodes_count'];
    normalized['releaseDate'] ??= normalized['released'];

    final rawGenres = normalized['genreList'] ?? normalized['genres'];
    if (rawGenres is List) {
      normalized['genreList'] = rawGenres.map((genre) {
        final map = _asStringMap(genre);
        if (map == null) return genre;
        return {'title': map['title'] ?? map['name'] ?? ''};
      }).toList();
    }

    final rawEpisodes =
        normalized['episodeList'] ??
        normalized['episodes_list'] ??
        normalized['episodes'];
    if (rawEpisodes is List) {
      normalized['episodeList'] = rawEpisodes.map((episode) {
        final map = _asStringMap(episode);
        if (map == null) return episode;
        return {
          ...map,
          'title': map['title'] ?? map['episode'] ?? map['name'] ?? 'Episode',
          'slug': map['slug'] ?? map['episodeId'] ?? map['id'],
        };
      }).toList();
    }

    final rawRecs =
        normalized['recommendedAnimeList'] ?? normalized['recommendations'];
    if (rawRecs is List) {
      normalized['recommendedAnimeList'] = rawRecs;
    }

    return AnimeDetail.fromJson(normalized, slug, provider: 'donghua');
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
    return parseDonghuaEpisodeResponse(json, slug);
  }

  @visibleForTesting
  EpisodeStreamData parseDonghuaEpisodeResponse(dynamic json, String slug) {
    final root = _asStringMap(json);
    if (root == null) {
      throw const AnimeApiException('Format episode donghua tidak dikenali.');
    }
    final payload = _asStringMap(root['data']) ?? root;
    final streaming = _asStringMap(payload['streaming']);
    final mainUrlMap = _asStringMap(streaming?['main_url']);
    final mainUrl = mainUrlMap?['url']?.toString().trim();

    final serverList = <Map<String, dynamic>>[];
    final rawServers = streaming?['servers'];
    if (rawServers is List) {
      for (final rawServer in rawServers) {
        final server = _asStringMap(rawServer);
        final url = server?['url']?.toString().trim();
        if (server == null || url == null || url.isEmpty) continue;
        serverList.add({
          'title': server['name']?.toString() ?? 'Server',
          'serverId': '',
          'url': url,
        });
      }
    }

    final defaultUrl =
        payload['defaultStreamingUrl']?.toString() ??
        (mainUrl != null && mainUrl.isNotEmpty
            ? mainUrl
            : serverList
                  .map((server) => server['url']?.toString())
                  .whereType<String>()
                  .firstOrNull);

    if (serverList.isEmpty && defaultUrl != null && defaultUrl.isNotEmpty) {
      serverList.add({
        'title': mainUrlMap?['name']?.toString() ?? 'Default',
        'serverId': '',
        'url': defaultUrl,
      });
    }

    final rawEpisodes =
        payload['episodeList'] ??
        payload['episodes_list'] ??
        payload['episodes'];
    final normalizedEpisodes = rawEpisodes is List
        ? rawEpisodes.map((episode) {
            final map = _asStringMap(episode);
            if (map == null) return episode;
            return {
              ...map,
              'title':
                  map['title'] ?? map['episode'] ?? map['name'] ?? 'Episode',
              'slug': map['slug'] ?? map['episodeId'] ?? map['id'],
            };
          }).toList()
        : const <dynamic>[];

    final downloadQualities = <Map<String, dynamic>>[];
    final rawDownloadUrl = _asStringMap(payload['download_url']);
    if (rawDownloadUrl != null) {
      for (final entry in rawDownloadUrl.entries) {
        final links = <Map<String, dynamic>>[];
        if (entry.value is Map) {
          for (final linkEntry in (entry.value as Map).entries) {
            final url = linkEntry.value?.toString().trim() ?? '';
            if (url.startsWith('http://') || url.startsWith('https://')) {
              links.add({
                'title': linkEntry.key.toString(),
                'serverId': '',
                'url': url,
              });
            }
          }
        }
        if (links.isNotEmpty) {
          downloadQualities.add({'title': entry.key, 'serverList': links});
        }
      }
    }

    final normalized = <String, dynamic>{
      'title':
          payload['title'] ?? payload['episode'] ?? 'Donghua Episode Streaming',
      'defaultStreamingUrl': defaultUrl,
      'episodeList': normalizedEpisodes,
      if (serverList.isNotEmpty)
        'server': {
          'qualities': [
            {'title': 'Streaming', 'serverList': serverList},
          ],
        },
      if (downloadQualities.isNotEmpty)
        'downloadServer': {'qualities': downloadQualities},
    };

    return EpisodeStreamData.fromJson(normalized, slug, provider: 'donghua');
  }

  // ==========================================
  // JIKAN (MYANIMELIST) INFORMATION API
  // ==========================================

  Future<dynamic> _fetchJikanJson(
    String path, {
    bool forceRefresh = false,
  }) async {
    final fullUrl = '$jikanBaseUrl$path';
    final cached = _jikanCache[fullUrl];
    if (!forceRefresh && cached != null && !cached.isExpired(jikanCacheTtl)) {
      return cached.data;
    }

    final cooldown = _jikanCooldownUntil;
    if (cooldown != null) {
      final remainingMs = cooldown.difference(DateTime.now()).inMilliseconds;
      if (remainingMs > 0) {
        if (cached != null) return cached.data;
        final waitSec = (remainingMs / 1000).ceil();
        throw AnimeApiException(
          'Batas request informasi anime tercapai. Coba lagi dalam $waitSec detik.',
          retryAfterSeconds: waitSec,
        );
      }
      _jikanCooldownUntil = null;
    }

    // Deduplicate concurrent identical Jikan requests to stay within rate limits.
    final inFlight = _jikanInFlightRequests[fullUrl];
    if (inFlight != null) return inFlight;

    final request = _jikanQueue.run(() => _performJikanFetch(fullUrl));
    _jikanInFlightRequests[fullUrl] = request;
    try {
      return await request;
    } finally {
      if (identical(_jikanInFlightRequests[fullUrl], request)) {
        _jikanInFlightRequests.remove(fullUrl);
      }
    }
  }

  Future<dynamic> _performJikanFetch(String fullUrl) async {
    final cooldown = _jikanCooldownUntil;
    if (cooldown != null && cooldown.isAfter(DateTime.now())) {
      if (_jikanCache.containsKey(fullUrl)) {
        return _jikanCache[fullUrl]!.data;
      }
      final waitSec =
          (cooldown.difference(DateTime.now()).inMilliseconds / 1000).ceil();
      throw AnimeApiException(
        'Batas request informasi anime tercapai. Coba lagi dalam $waitSec detik.',
        retryAfterSeconds: waitSec,
      );
    }

    try {
      final abort = Completer<void>();
      final request =
          http.AbortableRequest(
              'GET',
              Uri.parse(fullUrl),
              abortTrigger: abort.future,
            )
            ..headers.addAll({
              'Accept': 'application/json',
              'User-Agent': 'AnimeTube/1.0',
            });
      final response = await _httpClient
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            const Duration(seconds: 8),
            onTimeout: () {
              if (!abort.isCompleted) abort.complete();
              throw const AnimeApiException(
                'Database MyAnimeList (Jikan) sedang lambat atau tidak merespons. Coba lagi nanti.',
              );
            },
          );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = json.decode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          _putCacheEntry(
            _jikanCache,
            fullUrl,
            decoded,
            ttl: jikanCacheTtl,
            maxEntries: maxJikanCacheEntries,
          );
          return decoded;
        }
        return decoded;
      } else if (response.statusCode == 429) {
        final header = response.headers['retry-after'];
        final waitSec = header != null
            ? retryAfterSeconds(header).clamp(1, 30)
            : 2;
        final requestedUntil = DateTime.now().add(Duration(seconds: waitSec));
        if (_jikanCooldownUntil == null ||
            requestedUntil.isAfter(_jikanCooldownUntil!)) {
          _jikanCooldownUntil = requestedUntil;
        }
        if (_jikanCache.containsKey(fullUrl)) {
          return _jikanCache[fullUrl]!.data;
        }
        throw AnimeApiException(
          'Batas request informasi anime tercapai. Coba lagi dalam $waitSec detik.',
          retryAfterSeconds: waitSec,
        );
      } else if (response.statusCode == 404) {
        return null;
      } else {
        throw AnimeApiException(
          'Gagal memuat informasi anime dari database (HTTP ${response.statusCode}).',
        );
      }
    } catch (e) {
      if (_jikanCache.containsKey(fullUrl)) {
        return _jikanCache[fullUrl]!.data;
      }
      if (kDebugMode) {
        print('[JIKAN API ERROR] ${readableError(e)}');
      }
      rethrow;
    }
  }

  /// Search anime purely for information from MyAnimeList via Jikan
  Future<List<JikanAnimeInfo>> searchJikanAnime(
    String query, {
    int limit = 10,
    bool forceRefresh = false,
  }) async {
    final clean = Uri.encodeComponent(query.trim());
    if (clean.isEmpty) return const [];
    final json = await _fetchJikanJson(
      '/anime?q=$clean&limit=$limit',
      forceRefresh: forceRefresh,
    );
    if (json is! Map || json['data'] is! List) return const [];
    final results = <JikanAnimeInfo>[];
    for (final item in json['data'] as List) {
      if (item is Map) {
        results.add(JikanAnimeInfo.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return results;
  }

  /// Get comprehensive anime details from MyAnimeList via Jikan
  Future<JikanAnimeInfo?> getJikanAnimeDetail(
    int malId, {
    bool forceRefresh = false,
  }) async {
    final json = await _fetchJikanJson(
      '/anime/$malId/full',
      forceRefresh: forceRefresh,
    );
    if (json is! Map || json['data'] is! Map) return null;
    return JikanAnimeInfo.fromJson(
      Map<String, dynamic>.from(json['data'] as Map),
    );
  }

  /// Fetch characters and Japanese voice actors (seiyuu) for an anime
  Future<List<JikanCharacter>> getJikanCharacters(
    int malId, {
    bool forceRefresh = false,
  }) async {
    final json = await _fetchJikanJson(
      '/anime/$malId/characters',
      forceRefresh: forceRefresh,
    );
    if (json is! Map || json['data'] is! List) return const [];
    final characters = <JikanCharacter>[];
    for (final item in json['data'] as List) {
      if (item is Map) {
        characters.add(
          JikanCharacter.fromJson(Map<String, dynamic>.from(item)),
        );
      }
    }
    return characters;
  }

  /// Browse top anime from MyAnimeList
  Future<List<JikanAnimeInfo>> getJikanTopAnime({
    int page = 1,
    String? filter,
    bool forceRefresh = false,
  }) async {
    final filterQuery = filter != null && filter.isNotEmpty
        ? '&filter=$filter'
        : '';
    final json = await _fetchJikanJson(
      '/top/anime?page=$page$filterQuery',
      forceRefresh: forceRefresh,
    );
    if (json is! Map || json['data'] is! List) return const [];
    final results = <JikanAnimeInfo>[];
    for (final item in json['data'] as List) {
      if (item is Map) {
        results.add(JikanAnimeInfo.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return results;
  }

  /// Automatically find matching Jikan anime info based on raw title from provider
  Future<JikanAnimeInfo?> findJikanInfoByTitle(
    String rawTitle, {
    bool forceRefresh = false,
  }) async {
    final sanitized = _sanitizeTitleForSearch(rawTitle);
    if (sanitized.isEmpty) return null;

    try {
      final candidates = await searchJikanAnime(
        sanitized,
        limit: 5,
        forceRefresh: forceRefresh,
      );
      if (candidates.isEmpty) {
        // Try with first 3 keywords if sanitized has no match
        final words = rawTitle
            .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .take(3)
            .join(' ');
        if (words.isNotEmpty &&
            words.toLowerCase() != sanitized.toLowerCase()) {
          final fallback = await searchJikanAnime(
            words,
            limit: 3,
            forceRefresh: forceRefresh,
          );
          if (fallback.isNotEmpty) return fallback.first;
        }
        return null;
      }

      // Check for exact title match
      final lowerSanitized = sanitized.toLowerCase();
      for (final item in candidates) {
        if (item.title.toLowerCase() == lowerSanitized ||
            (item.titleEnglish != null &&
                item.titleEnglish!.toLowerCase() == lowerSanitized)) {
          return item;
        }
      }
      return candidates.first;
    } catch (_) {
      return null;
    }
  }

  String _sanitizeTitleForSearch(String title) {
    var clean = title;
    clean = clean.replaceAll(
      RegExp(
        r'\[.*?\]|\(.*?\)|subtitle\s+indonesia|sub\s+indo|batch|complete|tamat|season\s+\d+|s\d+|part\s+\d+|episode\s+\d+|eps\s+\d+',
        caseSensitive: false,
      ),
      ' ',
    );
    clean = clean.replaceAll(RegExp(r'[^a-zA-Z0-9\s-]'), ' ');
    clean = clean.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean;
  }
}
