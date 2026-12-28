import 'dart:convert';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/material.dart';

import '../services/anime_api_service.dart';
import '../services/storage_service.dart';

class StorageCenterScreen extends StatefulWidget {
  final Future<List<TaskRecord>> Function()? loadRecords;
  final Future<bool> Function(Task)? deleteFile;
  const StorageCenterScreen({super.key, this.loadRecords, this.deleteFile});
  @override
  State<StorageCenterScreen> createState() => _StorageCenterScreenState();
}

class _StorageCenterScreenState extends State<StorageCenterScreen> {
  final _api = AnimeApiService();
  final _storage = StorageService();
  List<TaskRecord> _records = [];
  final _selected = <String>{};
  bool _loading = true;
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  String _bytes(int value) => '${(value / 1048576).toStringAsFixed(2)} MB';
  String _title(TaskRecord record) {
    try {
      final data = json.decode(record.task.metaData);
      return data is Map
          ? data['title']?.toString() ?? record.task.displayName
          : record.task.displayName;
    } catch (_) {
      return record.task.displayName;
    }
  }

  Future<void> _load() async {
    try {
      final records =
          (await (widget.loadRecords ?? _api.getDownloadRecords)())
              .where((r) => r.status == TaskStatus.complete)
              .toList()
            ..sort((a, b) => b.expectedFileSize.compareTo(a.expectedFileSize));
      if (!mounted) return;
      setState(() {
        _records = records;
        _loading = false;
        _error = null;
        _selected.retainAll(records.map((r) => r.taskId));
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Daftar file belum dapat dibaca dari perangkat.';
        });
      }
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Hapus'),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _clearCache() async {
    if (_busy ||
        !await _confirm(
          'Bersihkan cache lokal?',
          'Cache respons API dan salinan detail akan dihapus. Video, koleksi, dan riwayat tetap ada. Detail offline perlu dimuat kembali saat online.',
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      _api.clearCache();
      await _storage.clearDetailSnapshots();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Cache API dan detail dihapus; video serta koleksi tetap tersimpan.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sebagian cache belum dapat dibersihkan. Coba lagi.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteSelected() async {
    if (_busy || _selected.isEmpty) return;
    final ids = Set<String>.from(_selected);
    if (!await _confirm(
      'Hapus ${ids.length} file?',
      'File pilihan dihapus permanen dan tidak dapat diurungkan. Koleksi dan riwayat tidak dihapus.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    var deleted = 0;
    try {
      final current = await (widget.loadRecords ?? _api.getDownloadRecords)();
      for (final record in current.where(
        (r) => ids.contains(r.taskId) && r.status == TaskStatus.complete,
      )) {
        try {
          if (await (widget.deleteFile ?? _api.deleteDownloadedFile)(
            record.task,
          )) {
            deleted++;
            _selected.remove(record.taskId);
          }
        } catch (_) {
          /* Keep failed records for retry. */
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$deleted file dihapus permanen; ${ids.length - deleted} tidak dihapus.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Penyimpanan belum dapat diakses. Pilihan tetap disimpan.',
            ),
          ),
        );
      }
    } finally {
      await _load();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _records.fold<int>(
      0,
      (sum, r) => sum + (r.expectedFileSize > 0 ? r.expectedFileSize : 0),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Pusat penyimpanan')),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: _busy || _loading || _selected.isEmpty
                ? null
                : _deleteSelected,
            icon: const Icon(Icons.delete_outline),
            label: Text('Hapus pilihan (${_selected.length})'),
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Video terdata: ${_bytes(bytes)} • ${_records.length} file',
                    ),
                    const Text(
                      'Ukuran dari laporan downloader, bukan hasil pemindaian disk. Ukuran tak diketahui tidak dijumlahkan.',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Payload cache API: ${_bytes(_api.cachePayloadBytes)}',
                    ),
                    Text('Detail tersimpan: ${_bytes(_storage.snapshotBytes)}'),
                    Text(
                      _storage.usesSnapshotDatabase
                          ? 'Cache detail: Drift / SQLite lokal'
                          : _storage.snapshotDatabaseUnavailable
                          ? 'Database cache belum tersedia; memakai penyimpanan lama.'
                          : 'Cache detail: penyimpanan lokal',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const Text(
                      'Tidak termasuk cache gambar dan kapasitas total perangkat.',
                      style: TextStyle(fontSize: 12),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: _busy ? null : _clearCache,
                          child: const Text('Bersihkan cache'),
                        ),
                        TextButton(
                          onPressed: _busy || _loading ? null : _load,
                          child: const Text('Muat ulang'),
                        ),
                      ],
                    ),
                    const Text(
                      'File terbesar lebih dahulu',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
            if (_busy || _loading)
              const SliverToBoxAdapter(child: LinearProgressIndicator()),
            if (_error != null || (!_loading && _records.isEmpty))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error ?? 'Belum ada file selesai diunduh.'),
                ),
              ),
            SliverList.builder(
              itemCount: _records.length,
              itemBuilder: (_, index) {
                final record = _records[index];
                return CheckboxListTile(
                  value: _selected.contains(record.taskId),
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          if (value == true) {
                            _selected.add(record.taskId);
                          } else {
                            _selected.remove(record.taskId);
                          }
                        }),
                  title: Text(
                    _title(record),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    record.expectedFileSize > 0
                        ? _bytes(record.expectedFileSize)
                        : 'Ukuran belum diketahui',
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
