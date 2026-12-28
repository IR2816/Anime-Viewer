import 'dart:async';
import 'dart:convert';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../utils/image_helper.dart';
import '../services/storage_service.dart';
import '../models/anime_provider.dart';

import '../services/anime_api_service.dart';
import '../theme/app_theme.dart';
import 'offline_player_screen.dart';
import '../utils/download_file_type.dart';
import '../widgets/dated_download_list.dart';

class DownloadsScreen extends StatefulWidget {
  final bool offlineOnly;
  const DownloadsScreen({super.key, this.offlineOnly = false});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen>
    with WidgetsBindingObserver {
  final _api = AnimeApiService();
  final _searchController = TextEditingController();
  StreamSubscription<TaskUpdate>? _subscription;
  Timer? _reloadDebounce;
  List<TaskRecord> _records = [];
  final Map<String, TaskProgressUpdate> _liveProgress = {};
  final Map<String, ValueNotifier<TaskProgressUpdate?>> _progressSignals = {};

  ValueNotifier<TaskProgressUpdate?> _progressFor(String id) =>
      _progressSignals.putIfAbsent(id, () => ValueNotifier(_liveProgress[id]));
  bool _loading = true;
  bool _refreshing = false;
  int _loadGeneration = 0;
  String? _error;
  String _query = '';
  _DownloadFilter _filter = _DownloadFilter.all;

  @override
  void initState() {
    super.initState();
    if (widget.offlineOnly) _filter = _DownloadFilter.complete;
    WidgetsBinding.instance.addObserver(this);
    _subscription = _api.downloadUpdates.listen(
      _handleDownloadUpdate,
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _error = AnimeApiService.readableError(error));
      },
    );
    _api.addListener(_scheduleLoad);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    _reloadDebounce?.cancel();
    _api.removeListener(_scheduleLoad);
    _searchController.dispose();
    for (final signal in _progressSignals.values) {
      signal.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reloadFromDatabase();
    }
  }

  void _handleDownloadUpdate(TaskUpdate update) {
    if (update.task.group != AnimeApiService.downloadGroup) return;
    if (update is TaskStatusUpdate && update.status.isFinalState) {
      _liveProgress.remove(update.task.taskId);
      _progressSignals[update.task.taskId]?.value = null;
    }
    if (update is TaskProgressUpdate) {
      _liveProgress[update.task.taskId] = update;
      final index = _records.indexWhere(
        (record) => record.taskId == update.task.taskId,
      );
      if (index >= 0 && mounted) {
        _records[index] = _records[index].copyWith(
          progress: update.progress,
          expectedFileSize: update.hasExpectedFileSize
              ? update.expectedFileSize
              : _records[index].expectedFileSize,
        );
        _progressFor(update.task.taskId).value = update;
        return;
      }
    }
    _scheduleLoad();
  }

  void _scheduleLoad() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 180), _load);
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    if (!_loading && mounted) setState(() => _refreshing = true);
    try {
      final records = await _api.getDownloadRecords();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _records = records.map((record) {
          final live = _liveProgress[record.taskId];
          if (live == null || live.progress < 0) return record;
          return record.copyWith(
            progress: live.progress,
            expectedFileSize: live.hasExpectedFileSize
                ? live.expectedFileSize
                : record.expectedFileSize,
          );
        }).toList();
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = AnimeApiService.readableError(error);
      });
    }
  }

  Future<void> _reloadFromDatabase() {
    _liveProgress.clear();
    for (final signal in _progressSignals.values) {
      signal.value = null;
    }
    return _load();
  }

  Map<String, dynamic> _metadata(Task task) {
    try {
      if (task.metaData.isEmpty) return {};
      return Map<String, dynamic>.from(json.decode(task.metaData) as Map);
    } catch (_) {
      return {};
    }
  }

  String _status(TaskStatus status) => switch (status) {
    TaskStatus.enqueued => 'Menunggu',
    TaskStatus.running => 'Mengunduh',
    TaskStatus.complete => 'Selesai',
    TaskStatus.notFound => 'File tidak ditemukan',
    TaskStatus.failed => 'Gagal',
    TaskStatus.canceled => 'Dibatalkan',
    TaskStatus.waitingToRetry => 'Menunggu retry',
    TaskStatus.paused => 'Dijeda',
  };

  Color _statusColor(TaskStatus status) => switch (status) {
    TaskStatus.complete => Colors.greenAccent,
    TaskStatus.failed || TaskStatus.notFound => Colors.redAccent,
    TaskStatus.paused || TaskStatus.waitingToRetry => Colors.orangeAccent,
    TaskStatus.canceled => AppTheme.ytTextTertiary,
    _ => AppTheme.ytRed,
  };

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
    return '${(mb / 1024).toStringAsFixed(2)} GB';
  }

  bool _isInvalidContent(TaskRecord record) =>
      _api.downloadContentError(record.task) != null;

  bool _matchesFilter(TaskRecord record) => switch (_filter) {
    _DownloadFilter.all => true,
    _DownloadFilter.active => !record.status.isFinalState,
    _DownloadFilter.complete =>
      record.status == TaskStatus.complete && !_isInvalidContent(record),
    _DownloadFilter.problem =>
      _isInvalidContent(record) ||
          record.status == TaskStatus.failed ||
          record.status == TaskStatus.notFound ||
          record.status == TaskStatus.canceled,
  };

  List<TaskRecord> get _visibleRecords {
    final normalizedQuery = _query.trim().toLowerCase();
    return _records.where((record) {
      if (widget.offlineOnly &&
          (record.status != TaskStatus.complete || _isInvalidContent(record))) {
        return false;
      }
      if (!_matchesFilter(record)) return false;
      if (normalizedQuery.isEmpty) return true;
      final metadata = _metadata(record.task);
      return [
        metadata['title'],
        metadata['quality'],
        metadata['provider'],
        Uri.tryParse(record.task.url)?.host,
        record.task.filename,
      ].any(
        (value) =>
            value?.toString().toLowerCase().contains(normalizedQuery) == true,
      );
    }).toList();
  }

  Future<void> _run(
    Future<bool> Function() action,
    String failedMessage,
  ) async {
    try {
      final success = await action();
      if (!success && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failedMessage)));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AnimeApiService.readableError(error))),
      );
    }
    await _load();
  }

  Future<void> _runBulk(
    Future<int> Function() action,
    String successLabel,
  ) async {
    try {
      final count = await action();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count download $successLabel.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AnimeApiService.readableError(error))),
        );
      }
    }
    await _load();
  }

  Future<void> _clearProblemRecords() async {
    final records = _records
        .where(
          (record) =>
              _isInvalidContent(record) ||
              record.status == TaskStatus.failed ||
              record.status == TaskStatus.notFound ||
              record.status == TaskStatus.canceled,
        )
        .toList();
    if (records.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.ytSurfaceElevated,
        title: const Text(
          'Bersihkan daftar bermasalah?',
          style: TextStyle(color: AppTheme.ytTextPrimary),
        ),
        content: Text(
          '${records.length} record gagal, dibatalkan, atau tidak ditemukan akan dihapus dari daftar.',
          style: const TextStyle(color: AppTheme.ytTextSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.ytRed),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Bersihkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    var failures = 0;
    for (final record in records) {
      try {
        final invalidContent = _isInvalidContent(record);
        if (invalidContent) {
          if (!await _api.deleteDownloadedFile(record.task)) {
            failures++;
          }
        } else {
          await _api.removeDownloadRecord(record.taskId);
        }
      } catch (_) {
        failures++;
      }
    }
    await _load();
    if (mounted && failures > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$failures record belum dapat dibersihkan. Coba lagi nanti.',
          ),
        ),
      );
    }
  }

  Future<void> _clearWatchedDownloads() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus video yang sudah ditonton?'),
        content: const Text(
          'File offline dengan progress minimal 90% akan dihapus permanen. Riwayat tontonan tetap disimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus file'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _runBulk(
      _api.cleanupWatchedDownloads,
      'yang sudah ditonton berhasil dihapus',
    );
  }

  Future<void> _resumeOrRetry(Task task, {bool retry = false}) async {
    final migrate = _api.needsDownloadMigration(task);
    if (migrate) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Pindahkan unduhan ke AB?'),
          content: const Text(
            'Unduhan ini dibuat mesin lama. Progres parsial tidak kompatibel '
            'dan download akan dimulai ulang dari nol. File yang sudah selesai '
            'tidak dihapus. Lanjutkan?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Mulai ulang'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _run(
      () => migrate || retry
          ? _api.retryDownload(task, confirmLegacyRestart: migrate)
          : _api.resumeDownload(task),
      'Unduhan belum dapat dilanjutkan.',
    );
  }

  Future<void> _removeRecord(TaskRecord record) async {
    try {
      if (record.status == TaskStatus.complete) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: AppTheme.ytSurfaceElevated,
            title: const Text(
              'Hapus file download?',
              style: TextStyle(color: AppTheme.ytTextPrimary),
            ),
            content: const Text(
              'File video akan dihapus permanen dari Download/AnimeTube.',
              style: TextStyle(color: AppTheme.ytTextSecondary),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.ytRed),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Hapus'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        final deleted = await _api.deleteDownloadedFile(record.task);
        if (!deleted && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'File tidak dapat dihapus. Record tetap disimpan agar bisa dicoba lagi.',
              ),
            ),
          );
        }
      } else {
        await _api.removeDownloadRecord(record.taskId);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AnimeApiService.readableError(error))),
        );
      }
    }
    await _load();
  }

  Future<void> _openRecord(TaskRecord record) async {
    final publicPath = _api.downloadPublicPath(record.task);
    final metadata = _metadata(record.task);
    if (isPlayableDownload(record.task.filename, metadata) &&
        publicPath != null &&
        publicPath.startsWith('content://') &&
        mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OfflinePlayerScreen(
            title: metadata['title']?.toString() ?? record.task.displayName,
            fileUri: publicPath,
          ),
        ),
      );
      return;
    }
    await _run(
      () => _api.openDownload(record.task),
      'File belum dapat dibuka.',
    );
  }

  String _recordStatusLabel(TaskRecord record) {
    try {
      if (_isInvalidContent(record)) return 'File tidak valid';
      if (record.status == TaskStatus.complete &&
          _api.downloadPublicPath(record.task) == null) {
        if (_api.isPublishingDownload(record.task)) return 'Memindahkan';
        if (_api.downloadPublishError(record.task) != null) {
          return 'Perlu dipindahkan';
        }
      }
      return _status(record.status);
    } catch (_) {
      return 'Selesai';
    }
  }

  Widget _buildAdmHeaderBar() {
    final activeList = _records.where((r) => !r.status.isFinalState).toList();
    final runningList = _records
        .where((r) => r.status == TaskStatus.running)
        .toList();
    final pausedList = _records
        .where((r) => r.status == TaskStatus.paused)
        .toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: AppTheme.ytSurfaceElevated,
        border: Border(
          bottom: BorderSide(color: AppTheme.ytBorder, width: 0.5),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.ytRed.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  runningList.isNotEmpty
                      ? Icons.downloading
                      : Icons.download_done,
                  color: AppTheme.ytRed,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeList.isEmpty
                          ? 'Tidak Ada Unduhan Aktif'
                          : '${activeList.length} Unduhan Aktif',
                      style: const TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      runningList.isNotEmpty
                          ? 'Mengunduh ${runningList.length} file • ${_api.usesAbDownloads ? "AB Download Manager" : "mesin lokal"}'
                          : activeList.isNotEmpty
                          ? 'Menunggu antrean atau jaringan yang sesuai'
                          : 'Siap mengunduh episode anime',
                      style: const TextStyle(
                        color: AppTheme.ytTextSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (activeList.isNotEmpty) ...[
                if (runningList.isNotEmpty)
                  IconButton(
                    tooltip: 'Jeda Semua',
                    style: IconButton.styleFrom(
                      backgroundColor: AppTheme.ytChipBackground,
                    ),
                    onPressed: () =>
                        _runBulk(_api.pauseAllDownloads, 'berhasil dijeda'),
                    icon: const Icon(
                      Icons.pause,
                      color: Colors.orangeAccent,
                      size: 20,
                    ),
                  )
                else if (pausedList.isNotEmpty)
                  IconButton(
                    tooltip: 'Lanjutkan Semua',
                    style: IconButton.styleFrom(
                      backgroundColor: AppTheme.ytChipBackground,
                    ),
                    onPressed: () => _runBulk(
                      _api.resumeAllDownloads,
                      'berhasil dilanjutkan',
                    ),
                    icon: const Icon(
                      Icons.play_arrow,
                      color: Colors.greenAccent,
                      size: 20,
                    ),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOverview() {
    final active = _records
        .where((record) => !record.status.isFinalState)
        .length;
    final complete = _records
        .where(
          (record) =>
              record.status == TaskStatus.complete &&
              !_isInvalidContent(record),
        )
        .length;
    final problems = _records
        .where(
          (record) =>
              _isInvalidContent(record) ||
              record.status == TaskStatus.failed ||
              record.status == TaskStatus.notFound ||
              record.status == TaskStatus.canceled,
        )
        .length;
    final offlineBytes = _records
        .where(
          (record) =>
              record.status == TaskStatus.complete &&
              !_isInvalidContent(record) &&
              record.expectedFileSize > 0,
        )
        .fold<int>(0, (sum, record) => sum + record.expectedFileSize);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: const BoxDecoration(
        color: AppTheme.ytBackground,
        border: Border(
          bottom: BorderSide(color: AppTheme.ytBorder, width: 0.5),
        ),
      ),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            style: const TextStyle(color: AppTheme.ytTextPrimary, fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Cari judul, kualitas, atau provider',
              hintStyle: const TextStyle(
                color: AppTheme.ytTextTertiary,
                fontSize: 13,
              ),
              prefixIcon: const Icon(
                Icons.search,
                color: AppTheme.ytTextSecondary,
                size: 20,
              ),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close, size: 18),
                    ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              filled: true,
              fillColor: AppTheme.ytSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppTheme.ytBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppTheme.ytBorder),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.folder_outlined, size: 15, color: AppTheme.ytRed),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Lokasi: Download/AnimeTube (Scoped Storage)',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppTheme.ytTextSecondary,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          if (complete > 0)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Row(
                children: [
                  const Icon(
                    Icons.offline_pin_rounded,
                    size: 15,
                    color: Colors.greenAccent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$complete file offline${offlineBytes > 0 ? ' • sekitar ${_formatBytes(offlineBytes)}' : ''}',
                    style: const TextStyle(
                      color: AppTheme.ytTextSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _FilterChip(
                  label: 'Semua',
                  count: _records.length,
                  selected: _filter == _DownloadFilter.all,
                  onSelected: () =>
                      setState(() => _filter = _DownloadFilter.all),
                ),
                _FilterChip(
                  label: 'Aktif',
                  count: active,
                  selected: _filter == _DownloadFilter.active,
                  onSelected: () =>
                      setState(() => _filter = _DownloadFilter.active),
                ),
                _FilterChip(
                  label: 'Offline',
                  count: complete,
                  selected: _filter == _DownloadFilter.complete,
                  onSelected: () =>
                      setState(() => _filter = _DownloadFilter.complete),
                ),
                _FilterChip(
                  label: 'Masalah',
                  count: problems,
                  selected: _filter == _DownloadFilter.problem,
                  onSelected: () =>
                      setState(() => _filter = _DownloadFilter.problem),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      appBar: AppBar(
        title: const Text('Download Manager'),
        actions: [
          if (_refreshing)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _refreshing ? null : _reloadFromDatabase,
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            tooltip: 'Kelola daftar',
            onSelected: (value) {
              if (value == 'clear_problems') _clearProblemRecords();
              if (value == 'clear_watched') _clearWatchedDownloads();
              if (value == 'pause_all') {
                _runBulk(_api.pauseAllDownloads, 'berhasil dijeda');
              }
              if (value == 'resume_all') {
                _runBulk(_api.resumeAllDownloads, 'berhasil dilanjutkan');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'pause_all',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.pause),
                  title: Text('Jeda semua unduhan'),
                ),
              ),
              PopupMenuItem(
                value: 'resume_all',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.play_arrow),
                  title: Text('Lanjutkan semua unduhan'),
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'clear_watched',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.auto_delete_outlined),
                  title: Text('Hapus yang sudah ditonton'),
                ),
              ),
              PopupMenuItem(
                value: 'clear_problems',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.cleaning_services_outlined),
                  title: Text('Bersihkan yang gagal'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.redAccent,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.ytTextSecondary),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _load,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.ytRed,
                      ),
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            )
          : _records.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.downloading,
                      size: 64,
                      color: AppTheme.ytTextTertiary,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Belum ada unduhan di Download Manager',
                      style: TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Pilih Unduh pada halaman episode lalu pilih server download di aplikasi.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.ytTextSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                _buildAdmHeaderBar(),
                _buildOverview(),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final records = _visibleRecords;
                      if (records.isEmpty) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Tidak ada download yang cocok dengan filter.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppTheme.ytTextSecondary),
                            ),
                          ),
                        );
                      }
                      return RefreshIndicator(
                        onRefresh: _reloadFromDatabase,
                        child: DatedDownloadList<TaskRecord>(
                          items: records,
                          dateOf: (record) => record.task.creationTime,
                          itemBuilder: (_, index) {
                            try {
                              final record = records[index];
                              final task = record.task;
                              final invalidContent = _isInvalidContent(record);
                              return ValueListenableBuilder<
                                TaskProgressUpdate?
                              >(
                                key: ValueKey(task.taskId),
                                valueListenable: _progressFor(task.taskId),
                                builder: (context, progress, _) => RepaintBoundary(
                                  child: DownloadItemCard(
                                    allowNetworkPoster: !widget.offlineOnly,
                                    key: ValueKey(task.taskId),
                                    record: record,
                                    metadata: _metadata(task),
                                    statusLabel: _recordStatusLabel(record),
                                    statusColor: invalidContent
                                        ? Colors.redAccent
                                        : record.status ==
                                                  TaskStatus.complete &&
                                              _api.downloadPublicPath(task) ==
                                                  null
                                        ? Colors.orangeAccent
                                        : _statusColor(record.status),
                                    publicPath: _api.downloadPublicPath(task),
                                    publishError: _api.downloadPublishError(
                                      task,
                                    ),
                                    isInvalidContent: invalidContent,
                                    isPublishing: _api.isPublishingDownload(
                                      task,
                                    ),
                                    liveProgress: progress,
                                    onOpen: () => _openRecord(record),
                                    onPause: () => _run(
                                      () => _api.pauseDownload(task),
                                      'Server tidak mendukung pause.',
                                    ),
                                    onResume: () => _resumeOrRetry(task),
                                    onRetry: () =>
                                        _resumeOrRetry(task, retry: true),
                                    onPublish: () => _run(
                                      () => _api.publishDownload(task),
                                      'File belum dapat dipindahkan ke folder Download.',
                                    ),
                                    onCancel: () => _run(
                                      () => _api.cancelDownload(task),
                                      'Download tidak dapat dibatalkan.',
                                    ),
                                    onRemove: () => _removeRecord(record),
                                  ),
                                ),
                              );
                            } catch (_) {
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.ytSurfaceElevated,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  'Data unduhan ini bermasalah atau tidak lengkap.',
                                  style: TextStyle(
                                    color: AppTheme.ytTextSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

enum _DownloadFilter { all, active, complete, problem }

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onSelected;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: selected,
        onSelected: (_) => onSelected(),
        visualDensity: VisualDensity.compact,
        selectedColor: AppTheme.ytRed,
        labelStyle: TextStyle(
          color: selected ? Colors.white : AppTheme.ytTextPrimary,
          fontSize: 12,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }
}

class DownloadItemCard extends StatelessWidget {
  final bool allowNetworkPoster;
  final TaskRecord record;
  final Map<String, dynamic> metadata;
  final String statusLabel;
  final Color statusColor;
  final String? publicPath;
  final String? publishError;
  final bool isInvalidContent;
  final bool isPublishing;
  final TaskProgressUpdate? liveProgress;
  final VoidCallback onOpen;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onRetry;
  final VoidCallback onPublish;
  final VoidCallback onCancel;
  final VoidCallback onRemove;

  const DownloadItemCard({
    super.key,
    this.allowNetworkPoster = true,
    required this.record,
    required this.metadata,
    required this.statusLabel,
    required this.statusColor,
    required this.publicPath,
    required this.publishError,
    required this.isInvalidContent,
    required this.isPublishing,
    required this.liveProgress,
    required this.onOpen,
    required this.onPause,
    required this.onResume,
    required this.onRetry,
    required this.onPublish,
    required this.onCancel,
    required this.onRemove,
  });

  String _formatBytes(int bytes) {
    if (bytes < 0) return '';
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }

  String _formatCreatedAt(DateTime value) {
    final local = value.toLocal();
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    return '${twoDigits(local.day)}/${twoDigits(local.month)} '
        '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
  }

  String? _errorText() {
    if (publishError != null) return publishError;
    final exception = record.exception;
    if (exception == null) return null;
    if (exception is TaskHttpException && exception.httpResponseCode > 0) {
      return 'Server menolak download (HTTP ${exception.httpResponseCode}). Tautan mungkin kedaluwarsa.';
    }
    if (exception is TaskConnectionException) {
      return 'Koneksi terputus atau server tidak dapat dijangkau.';
    }
    if (exception is TaskFileSystemException) {
      return 'Penyimpanan tidak cukup atau file tidak dapat dibuat.';
    }
    final desc = exception.description;
    return desc.isEmpty ? 'Download gagal tanpa detail dari sistem.' : desc;
  }

  String _getFileExtension(String filename) {
    final dot = filename.lastIndexOf('.');
    if (dot > 0 && dot < filename.length - 1) {
      return filename.substring(dot + 1).toUpperCase();
    }
    return 'FILE';
  }

  @override
  Widget build(BuildContext context) {
    final task = record.task;
    final latestProgress = liveProgress != null && liveProgress!.progress >= 0
        ? liveProgress!.progress
        : record.progress;
    final progress = latestProgress.isFinite
        ? latestProgress.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final title = metadata['title']?.toString() ?? task.displayName;
    final quality = metadata['quality']?.toString() ?? 'Video';
    final providerId = metadata['provider']?.toString() ?? '';
    final provider = AnimeProviders.isSelectable(providerId)
        ? AnimeProviders.byId(providerId).name
        : 'Provider tidak diketahui';
    final sourceHost = Uri.tryParse(task.url)?.host ?? '';
    var poster = metadata['poster']?.toString() ?? '';
    if (poster.isEmpty) {
      for (final history in StorageService().getHistory()) {
        if (history.provider == providerId &&
            history.episodeId == metadata['episodeId']) {
          poster = history.poster;
          break;
        }
      }
    }
    final expectedFileSize = liveProgress?.hasExpectedFileSize == true
        ? liveProgress!.expectedFileSize
        : record.expectedFileSize;
    final transferred = expectedFileSize > 0
        ? (expectedFileSize * progress).round()
        : -1;
    final transferParts = <String>[
      if (expectedFileSize > 0)
        '${_formatBytes(transferred)} / ${_formatBytes(expectedFileSize)}',
      if (liveProgress?.hasNetworkSpeed == true)
        liveProgress!.networkSpeedAsString,
      if (liveProgress?.hasTimeRemaining == true)
        'sisa ${liveProgress!.timeRemainingAsString}',
    ];
    final errorText = _errorText();
    final ext = _getFileExtension(task.filename);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.ytSurfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.ytBorder, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 88,
                  height: 124,
                  child: poster.isEmpty || !allowNetworkPoster
                      ? ColoredBox(
                          color: AppTheme.ytSurface,
                          child: Center(
                            child: Text(
                              ext,
                              style: const TextStyle(
                                color: AppTheme.ytTextSecondary,
                              ),
                            ),
                          ),
                        )
                      : CachedNetworkImage(
                          imageUrl: ImageHelper.getProxiedUrl(poster),
                          fit: BoxFit.cover,
                          memCacheWidth: ImageHelper.decodeWidth(context, 88),
                          fadeInDuration: ImageHelper.fadeDuration(context),
                          placeholder: (_, _) => const ColoredBox(
                            color: AppTheme.ytSurface,
                            child: Icon(Icons.movie_outlined),
                          ),
                          errorWidget: (_, _, _) => const ColoredBox(
                            color: AppTheme.ytSurface,
                            child: Icon(Icons.movie_outlined),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$provider • $quality',
                      style: const TextStyle(
                        color: AppTheme.ytTextSecondary,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      sourceHost.isEmpty ? 'Situs tidak diketahui' : sourceHost,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.brandCyan,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      expectedFileSize > 0
                          ? _formatBytes(expectedFileSize)
                          : 'Ukuran belum diketahui',
                      style: const TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$statusLabel • ${_formatCreatedAt(task.creationTime)}',
                      style: TextStyle(color: statusColor, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: record.status == TaskStatus.enqueued ? null : progress,
            color: statusColor,
            backgroundColor: AppTheme.ytBackground,
            minHeight: 5,
            borderRadius: BorderRadius.circular(3),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  record.status == TaskStatus.complete
                      ? isInvalidContent
                            ? 'File ditolak validasi keamanan'
                            : publicPath == null
                            ? isPublishing
                                  ? 'Memindahkan ke Download/AnimeTube…'
                                  : 'File siap di penyimpanan privat'
                            : 'Folder: Download/AnimeTube'
                      : transferParts.isEmpty
                      ? '${(progress * 100).round()}%'
                      : '${(progress * 100).round()}% • ${transferParts.join(' • ')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.ytTextTertiary,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          if (errorText != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.3),
                  width: 0.5,
                ),
              ),
              child: Text(
                errorText,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.redAccent,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            children: [
              if (record.status == TaskStatus.complete && !isInvalidContent)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.green,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onOpen,
                  icon: Icon(
                    isPlayableDownload(task.filename, metadata)
                        ? Icons.play_arrow
                        : Icons.open_in_new,
                    size: 16,
                  ),
                  label: Text(
                    isPlayableDownload(task.filename, metadata)
                        ? 'Buka / Putar'
                        : 'Buka file',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              if (record.status == TaskStatus.running)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onPause,
                  icon: const Icon(Icons.pause, size: 16),
                  label: const Text('Jeda', style: TextStyle(fontSize: 12)),
                ),
              if (record.status == TaskStatus.paused)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.orange,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onResume,
                  icon: const Icon(Icons.play_arrow, size: 16),
                  label: const Text(
                    'Lanjutkan',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              if (isInvalidContent ||
                  record.status == TaskStatus.failed ||
                  record.status == TaskStatus.notFound)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.ytRed,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text(
                    'Coba lagi',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              if (record.status == TaskStatus.complete &&
                  !isInvalidContent &&
                  publicPath == null &&
                  !isPublishing)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onPublish,
                  icon: const Icon(Icons.drive_file_move_outline, size: 16),
                  label: const Text(
                    'Pindahkan',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              if (!record.status.isFinalState ||
                  record.status == TaskStatus.paused)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onCancel,
                  icon: const Icon(
                    Icons.close,
                    size: 16,
                    color: AppTheme.ytTextSecondary,
                  ),
                  label: const Text(
                    'Batal',
                    style: TextStyle(
                      color: AppTheme.ytTextSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (record.status.isFinalState)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onRemove,
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 16,
                    color: AppTheme.ytRed,
                  ),
                  label: Text(
                    record.status == TaskStatus.complete
                        ? 'Hapus file'
                        : 'Hapus daftar',
                    style: const TextStyle(color: AppTheme.ytRed, fontSize: 12),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
