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
  StreamSubscription<TaskUpdate>? _subscription;
  Timer? _reloadDebounce;
  List<TaskRecord> _records = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _subscription = _api.downloadUpdates.listen((_) {
      _reloadDebounce?.cancel();
      _reloadDebounce = Timer(const Duration(milliseconds: 250), _load);
    });
    _api.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _reloadDebounce?.cancel();
    _api.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final records = await _api.getDownloadRecords();
      if (!mounted) return;
      setState(() {
        _records = records;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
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

  Future<void> _run(
    Future<bool> Function() action,
    String failedMessage,
  ) async {
    final success = await action();
    if (!success && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failedMessage)));
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      appBar: AppBar(
        title: const Text('Download Manager'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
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
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _records.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, index) => _DownloadCard(
                  record: _records[index],
                  metadata: _metadata(_records[index].task),
                  statusLabel: _status(_records[index].status),
                  statusColor: _statusColor(_records[index].status),
                  publicPath: _api.downloadPublicPath(_records[index].task),
                  onOpen: () => _run(
                    () => _api.openDownload(_records[index].task),
                    'File belum dapat dibuka.',
                  ),
                  onPause: () => _run(
                    () => _api.pauseDownload(_records[index].task),
                    'Server tidak mendukung pause.',
                  ),
                  onResume: () => _run(
                    () => _api.resumeDownload(_records[index].task),
                    'Download tidak dapat dilanjutkan.',
                  ),
                  onCancel: () => _run(
                    () => _api.cancelDownload(_records[index].task),
                    'Download tidak dapat dibatalkan.',
                  ),
                  onRemove: () async {
                    final record = _records[index];
                    if (record.status == TaskStatus.complete) {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Hapus file download?'),
                          content: const Text(
                            'File video akan dihapus permanen dari penyimpanan aplikasi.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              child: const Text('Batal'),
                            ),
                            FilledButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, true),
                              child: const Text('Hapus'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed != true) return;
                      await _api.deleteDownloadedFile(record.task);
                    } else {
                      await _api.removeDownloadRecord(record.task.taskId);
                    }
                    await _load();
                  },
                ),
              ),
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
  final VoidCallback onOpen;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onCancel;
  final VoidCallback onRemove;

  const _DownloadCard({
    required this.record,
    required this.metadata,
    required this.statusLabel,
    required this.statusColor,
    required this.publicPath,
    required this.onOpen,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final task = record.task;
    final progress = record.progress.isFinite
        ? record.progress.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final title = metadata['title']?.toString() ?? task.displayName;
    final quality = metadata['quality']?.toString() ?? 'Video';
    final provider = metadata['provider']?.toString().toUpperCase() ?? '';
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
                      '$quality${provider.isEmpty ? '' : ' • $provider'}',
                      style: const TextStyle(
                        color: AppTheme.ytTextSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                statusLabel,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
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
          Text(
            record.status == TaskStatus.complete
                ? publicPath == null
                      ? 'Menyiapkan file di folder Download…'
                      : 'Download/AnimeTube/${task.filename}'
                : '${(progress * 100).round()}%',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppTheme.ytTextTertiary,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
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
              if (record.status == TaskStatus.paused ||
                  record.status == TaskStatus.failed)
                TextButton.icon(
                  onPressed: onResume,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Lanjutkan'),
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
