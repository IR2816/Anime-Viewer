import 'dart:async';
import 'dart:convert';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/material.dart';

import '../services/anime_api_service.dart';
import '../theme/app_theme.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  final _api = AnimeApiService();
  final _searchController = TextEditingController();
  StreamSubscription<TaskUpdate>? _subscription;
  Timer? _reloadDebounce;
  List<TaskRecord> _records = [];
  final Map<String, TaskProgressUpdate> _liveProgress = {};
  bool _loading = true;
  bool _refreshing = false;
  int _loadGeneration = 0;
  String? _error;
  String _query = '';
  _DownloadFilter _filter = _DownloadFilter.all;

  @override
  void initState() {
    super.initState();
    _subscription = _api.downloadUpdates.listen(_handleDownloadUpdate);
    _api.addListener(_scheduleLoad);
    _load();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _reloadDebounce?.cancel();
    _api.removeListener(_scheduleLoad);
    _searchController.dispose();
    super.dispose();
  }

  void _handleDownloadUpdate(TaskUpdate update) {
    if (update.task.group != AnimeApiService.downloadGroup) return;
    if (update is TaskProgressUpdate) {
      _liveProgress[update.task.taskId] = update;
      final index = _records.indexWhere(
        (record) => record.taskId == update.task.taskId,
      );
      if (index >= 0 && mounted) {
        setState(() {
          _records[index] = _records[index].copyWith(
            progress: update.progress,
            expectedFileSize: update.hasExpectedFileSize
                ? update.expectedFileSize
                : _records[index].expectedFileSize,
          );
        });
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
        _records = records;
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

  Map<String, dynamic> _metadata(Task task) {
    try {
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
    TaskStatus.waitingToRetry => 'Menunggu percobaan ulang',
    TaskStatus.paused => 'Dijeda',
  };

  Color _statusColor(TaskStatus status) => switch (status) {
    TaskStatus.complete => Colors.greenAccent,
    TaskStatus.failed || TaskStatus.notFound => Colors.redAccent,
    TaskStatus.paused || TaskStatus.waitingToRetry => Colors.orangeAccent,
    TaskStatus.canceled => AppTheme.ytTextTertiary,
    _ => AppTheme.ytRed,
  };

  bool _matchesFilter(TaskRecord record) => switch (_filter) {
    _DownloadFilter.all => true,
    _DownloadFilter.active => !record.status.isFinalState,
    _DownloadFilter.complete => record.status == TaskStatus.complete,
    _DownloadFilter.problem =>
      record.status == TaskStatus.failed ||
          record.status == TaskStatus.notFound ||
          record.status == TaskStatus.canceled,
  };

  List<TaskRecord> get _visibleRecords {
    final normalizedQuery = _query.trim().toLowerCase();
    return _records.where((record) {
      if (!_matchesFilter(record)) return false;
      if (normalizedQuery.isEmpty) return true;
      final metadata = _metadata(record.task);
      return [
        metadata['title'],
        metadata['quality'],
        metadata['provider'],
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

  Future<void> _clearProblemRecords() async {
    final records = _records
        .where(
          (record) =>
              record.status == TaskStatus.failed ||
              record.status == TaskStatus.notFound ||
              record.status == TaskStatus.canceled,
        )
        .toList();
    if (records.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Bersihkan daftar bermasalah?'),
        content: Text(
          '${records.length} record gagal, dibatalkan, atau tidak ditemukan akan dihapus dari daftar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Bersihkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    for (final record in records) {
      await _api.removeDownloadRecord(record.taskId);
    }
    await _load();
  }

  Future<void> _removeRecord(TaskRecord record) async {
    try {
      if (record.status == TaskStatus.complete) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Hapus file download?'),
            content: const Text(
              'File video akan dihapus permanen dari Download/AnimeTube.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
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

  String _recordStatusLabel(TaskRecord record) {
    if (record.status == TaskStatus.complete &&
        _api.downloadPublicPath(record.task) == null) {
      if (_api.isPublishingDownload(record.task)) return 'Memindahkan';
      if (_api.downloadPublishError(record.task) != null) {
        return 'Perlu dipindahkan';
      }
    }
    return _status(record.status);
  }

  Widget _buildOverview() {
    final active = _records
        .where((record) => !record.status.isFinalState)
        .length;
    final complete = _records
        .where((record) => record.status == TaskStatus.complete)
        .length;
    final problems = _records
        .where(
          (record) =>
              record.status == TaskStatus.failed ||
              record.status == TaskStatus.notFound ||
              record.status == TaskStatus.canceled,
        )
        .length;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: const BoxDecoration(
        color: AppTheme.ytBackground,
        border: Border(bottom: BorderSide(color: AppTheme.ytBorder)),
      ),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Cari judul, kualitas, atau provider',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(
                Icons.folder_outlined,
                size: 16,
                color: AppTheme.ytTextTertiary,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Internal Storage/Download/AnimeTube',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppTheme.ytTextTertiary,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 34,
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
                  label: 'Selesai',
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
            onPressed: _refreshing ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            tooltip: 'Kelola daftar',
            onSelected: (value) {
              if (value == 'clear_problems') _clearProblemRecords();
            },
            itemBuilder: (_) => const [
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
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.ytTextSecondary),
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
                      Icons.download_done_outlined,
                      size: 54,
                      color: AppTheme.ytTextTertiary,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Belum ada download',
                      style: TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Pilih Unduh pada halaman episode lalu pilih Download di aplikasi.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.ytTextSecondary),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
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
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: records.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, index) {
                            final record = records[index];
                            final task = record.task;
                            return _DownloadCard(
                              record: record,
                              metadata: _metadata(task),
                              statusLabel: _recordStatusLabel(record),
                              statusColor:
                                  record.status == TaskStatus.complete &&
                                      _api.downloadPublicPath(task) == null
                                  ? Colors.orangeAccent
                                  : _statusColor(record.status),
                              publicPath: _api.downloadPublicPath(task),
                              publishError: _api.downloadPublishError(task),
                              isPublishing: _api.isPublishingDownload(task),
                              liveProgress: _liveProgress[task.taskId],
                              onOpen: () => _run(
                                () => _api.openDownload(task),
                                'File belum dapat dibuka.',
                              ),
                              onPause: () => _run(
                                () => _api.pauseDownload(task),
                                'Server tidak mendukung pause.',
                              ),
                              onResume: () => _run(
                                () => _api.resumeDownload(task),
                                'Download tidak dapat dilanjutkan.',
                              ),
                              onRetry: () => _run(
                                () => _api.retryDownload(task),
                                'Download gagal dimulai ulang.',
                              ),
                              onPublish: () => _run(
                                () => _api.publishDownload(task),
                                'File belum dapat dipindahkan ke folder Download.',
                              ),
                              onCancel: () => _run(
                                () => _api.cancelDownload(task),
                                'Download tidak dapat dibatalkan.',
                              ),
                              onRemove: () => _removeRecord(record),
                            );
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
        label: Text('$label  $count'),
        selected: selected,
        onSelected: (_) => onSelected(),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _DownloadCard extends StatelessWidget {
  final TaskRecord record;
  final Map<String, dynamic> metadata;
  final String statusLabel;
  final Color statusColor;
  final String? publicPath;
  final String? publishError;
  final bool isPublishing;
  final TaskProgressUpdate? liveProgress;
  final VoidCallback onOpen;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onRetry;
  final VoidCallback onPublish;
  final VoidCallback onCancel;
  final VoidCallback onRemove;

  const _DownloadCard({
    required this.record,
    required this.metadata,
    required this.statusLabel,
    required this.statusColor,
    required this.publicPath,
    required this.publishError,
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
    return exception.description.isEmpty
        ? 'Download gagal tanpa detail dari sistem.'
        : exception.description;
  }

  @override
  Widget build(BuildContext context) {
    final task = record.task;
    final progress = record.progress.isFinite
        ? record.progress.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final title = metadata['title']?.toString() ?? task.displayName;
    final quality = metadata['quality']?.toString() ?? 'Video';
    final provider = metadata['provider']?.toString().toUpperCase() ?? '';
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
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.ytSurfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.ytBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.video_file_outlined, color: AppTheme.ytRed),
              const SizedBox(width: 10),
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
                      ),
                    ),
                    Text(
                      '$quality${provider.isEmpty ? '' : ' • $provider'}'
                      ' • ${_formatCreatedAt(task.creationTime)}',
                      style: const TextStyle(
                        color: AppTheme.ytTextSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 112),
                child: Text(
                  statusLabel,
                  maxLines: 2,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: record.status == TaskStatus.enqueued ? null : progress,
            color: statusColor,
            backgroundColor: AppTheme.ytBackground,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  record.status == TaskStatus.complete
                      ? publicPath == null
                            ? isPublishing
                                  ? 'Memindahkan ke Download/AnimeTube…'
                                  : 'File masih berada di penyimpanan privat'
                            : 'Download/AnimeTube • file siap dibuka'
                      : transferParts.isEmpty
                      ? '${(progress * 100).round()}%'
                      : '${(progress * 100).round()}% • ${transferParts.join(' • ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.ytTextTertiary,
                    fontSize: 10,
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
                color: Colors.redAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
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
              if (record.status == TaskStatus.complete)
                TextButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Buka'),
                ),
              if (record.status == TaskStatus.running)
                TextButton.icon(
                  onPressed: onPause,
                  icon: const Icon(Icons.pause),
                  label: const Text('Jeda'),
                ),
              if (record.status == TaskStatus.paused)
                TextButton.icon(
                  onPressed: onResume,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Lanjutkan'),
                ),
              if (record.status == TaskStatus.failed ||
                  record.status == TaskStatus.notFound)
                TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba lagi'),
                ),
              if (record.status == TaskStatus.complete &&
                  publicPath == null &&
                  !isPublishing)
                TextButton.icon(
                  onPressed: onPublish,
                  icon: const Icon(Icons.drive_file_move_outline),
                  label: const Text('Pindahkan'),
                ),
              if (!record.status.isFinalState ||
                  record.status == TaskStatus.paused)
                TextButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.close),
                  label: const Text('Batal'),
                ),
              if (record.status.isFinalState)
                TextButton.icon(
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(
                    record.status == TaskStatus.complete
                        ? 'Hapus file'
                        : 'Hapus daftar',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
