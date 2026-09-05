import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../services/anime_api_service.dart';
import '../services/picture_in_picture_service.dart';
import '../services/backup_file_service.dart';
import 'watch_screen.dart';
import 'anime_detail_screen.dart';
import 'downloads_screen.dart';
import '../utils/image_helper.dart';
import '../widgets/provider_picker_sheet.dart';
import '../widgets/anime_glass_surface.dart';

class LibraryScreen extends StatefulWidget {
  final String currentProvider;
  final Function(String) onProviderChanged;

  const LibraryScreen({
    super.key,
    required this.currentProvider,
    required this.onProviderChanged,
  });

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _storage = StorageService();
  final _apiService = AnimeApiService();
  String _historyFilter = 'all';
  bool _onlyCurrentProvider = false;
  bool _sortHistoryByTitle = false;

  @override
  void initState() {
    super.initState();
    _storage.addListener(_onUpdate);
    _apiService.addListener(_onUpdate);
  }

  @override
  void dispose() {
    _storage.removeListener(_onUpdate);
    _apiService.removeListener(_onUpdate);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _removeHistoryItem(WatchHistoryItem item) async {
    await _storage.removeFromHistory(item.episodeId, provider: item.provider);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${item.episodeTitle} dihapus dari riwayat.'),
          action: SnackBarAction(
            label: 'Urungkan',
            onPressed: () => _storage.saveHistory(item),
          ),
        ),
      );
  }

  String _watchStatus(WatchHistoryItem item) {
    if (item.isCompleted) return 'Selesai ditonton';
    if (item.watchedDurationSeconds == 0) return 'Sudah dibuka';
    return 'Menonton ${(item.progress * 100).round()}%';
  }

  String _formatDuration(int seconds) {
    final duration = Duration(seconds: seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final secs = duration.inSeconds.remainder(60);
    if (hours > 0) return '${hours}j ${minutes}m';
    if (minutes > 0) return '${minutes}m ${secs}d';
    return '${secs}d';
  }

  String _providerHealthLabel(String provider) {
    final data = _storage.getProviderHealth()[provider];
    if (data == null) return 'Belum ada data lokal';
    final success = (data['successes'] as num?)?.toInt() ?? 0;
    final failure = (data['failures'] as num?)?.toInt() ?? 0;
    if (failure >= 3 && failure > success) return 'Sering gagal';
    if (failure > 0) return 'Perlu dipantau';
    return 'Normal';
  }

  Future<void> _copyDiagnostics() async {
    final health = _storage.getProviderHealth()[widget.currentProvider] ?? {};
    final report = <String>[
      'AnimeTube diagnostics (tanpa credential)',
      'Provider: ${widget.currentProvider}',
      'Status lokal: ${_providerHealthLabel(widget.currentProvider)}',
      'Request window: ${_apiService.usedRequestsInWindow}/45',
      'Sisa request: ${_apiService.remainingRequests}',
      'Reset: ${_apiService.secondsUntilReset} detik',
      'Request sesi: ${_apiService.networkRequestsThisSession}',
      'Cache hit sesi: ${_apiService.cacheHits}',
      'Cache entries: ${_apiService.cacheSize}',
      'Sukses provider: ${health['successes'] ?? 0}',
      'Gagal provider: ${health['failures'] ?? 0}',
      'Error terakhir: ${health['lastError'] ?? '-'}',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: report));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Laporan diagnostik aman disalin.')),
      );
    }
  }

  Future<void> _copyBackup() async {
    try {
      final backup = await _storage.exportBackup();
      await Clipboard.setData(ClipboardData(text: backup));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Backup disalin. Simpan teks ini di tempat aman.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup belum dapat dibuat.')),
      );
    }
  }

  Future<void> _restoreBackupFromClipboard() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final rawBackup = clipboard?.text?.trim() ?? '';
    if (!mounted) return;
    if (rawBackup.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard tidak berisi teks backup.')),
      );
      return;
    }

    await _restoreBackup(rawBackup);
  }

  Future<void> _exportBackupFile() async {
    final backup = await _storage.exportBackup();
    final saved = await BackupFileService.exportBackup(backup);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'File backup berhasil disimpan.'
              : 'Penyimpanan file dibatalkan atau belum didukung.',
        ),
      ),
    );
  }

  Future<void> _restoreBackupFromFile() async {
    final rawBackup = await BackupFileService.importBackup();
    if (!mounted || rawBackup == null || rawBackup.trim().isEmpty) return;
    await _restoreBackup(rawBackup.trim());
  }

  Future<void> _restoreBackup(String rawBackup) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.ytSurfaceElevated,
        title: const Text(
          'Pulihkan data lokal?',
          style: TextStyle(color: AppTheme.ytTextPrimary),
        ),
        content: const Text(
          'Koleksi, riwayat, Tonton Nanti, Like, provider, dan riwayat pencarian saat ini akan diganti dengan isi backup.',
          style: TextStyle(color: AppTheme.ytTextSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.ytRed),
            child: const Text('Pulihkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final result = await _storage.importBackup(rawBackup);
      widget.onProviderChanged(_storage.getSelectedProvider());
      await PictureInPictureService().setPrivacyShield(
        _storage.getPrivacyShieldEnabled(),
      );
      await PictureInPictureService().configure(
        _storage.getPictureInPictureEnabled(),
      );
      await _apiService.configureDownloadPolicy();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Data dipulihkan: ${result.subscriptions} koleksi, ${result.watchLater} Tonton Nanti, ${result.history} riwayat.',
          ),
        ),
      );
    } on FormatException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data belum dapat dipulihkan.')),
      );
    }
  }

  void _showWatchStats() {
    final stats = _storage.getLocalWatchStats();
    final seconds = stats['watchedSeconds'] as int;
    final providers = (stats['providers'] as Map<String, int>).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Statistik Nonton Lokal',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _ProfileStat(
                    icon: Icons.schedule_rounded,
                    value: _formatDuration(seconds),
                    label: 'posisi tercatat',
                  ),
                  _ProfileStat(
                    icon: Icons.play_circle_outline,
                    value: '${stats['episodes']}',
                    label: 'episode dibuka',
                  ),
                  _ProfileStat(
                    icon: Icons.check_circle_outline,
                    value: '${stats['completed']}',
                    label: 'selesai',
                  ),
                ],
              ),
              if (providers.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'Paling sering: ${AnimeProviders.byId(providers.first.key).name} (${providers.first.value} episode)',
                ),
              ],
              const SizedBox(height: 10),
              const Text(
                'Dihitung dari riwayat perangkat ini dan tidak mengirim data ke server.',
                style: TextStyle(color: AppTheme.ytTextSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBookmarks() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final items = _storage.getPlaybackBookmarks();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.72,
              child: Column(
                children: [
                  const ListTile(
                    title: Text('Bookmark Waktu'),
                    subtitle: Text('Momen favorit tersimpan lokal.'),
                  ),
                  Expanded(
                    child: items.isEmpty
                        ? const Center(
                            child: Text('Belum ada bookmark dari player.'),
                          )
                        : ListView.builder(
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final item = items[index];
                              return ListTile(
                                leading: const Icon(Icons.bookmark_rounded),
                                title: Text(
                                  item.note.isEmpty
                                      ? item.episodeTitle
                                      : item.note,
                                ),
                                subtitle: Text(
                                  '${item.animeTitle} • ${_formatDuration(item.positionSeconds)}',
                                ),
                                trailing: IconButton(
                                  tooltip: 'Hapus bookmark',
                                  onPressed: () async {
                                    await _storage.removePlaybackBookmark(
                                      item.id,
                                    );
                                    setSheetState(() {});
                                  },
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                  ),
                                ),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => WatchScreen(
                                      episodeSlug: item.episodeId,
                                      startPosition: Duration(
                                        seconds: item.positionSeconds,
                                      ),
                                      animeTitle: item.animeTitle,
                                      poster: item.poster,
                                      animeSlug: item.animeId,
                                      provider: item.provider,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showHomeSectionOrder() async {
    final labels = <String, String>{
      'continue': 'Lanjut nonton',
      'spotlight': 'Pilihan minggu ini',
      'feed': 'Rilis terbaru',
    };
    final order = _storage.getHomeSectionOrder();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Urutan Beranda'),
          content: SizedBox(
            width: 360,
            height: 230,
            child: ReorderableListView.builder(
              itemCount: order.length,
              onReorder: (oldIndex, newIndex) {
                if (newIndex > oldIndex) newIndex--;
                final value = order.removeAt(oldIndex);
                order.insert(newIndex, value);
                setDialogState(() {});
              },
              itemBuilder: (context, index) => ListTile(
                key: ValueKey(order[index]),
                leading: const Icon(Icons.drag_handle_rounded),
                title: Text(labels[order[index]] ?? order[index]),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                await _storage.setHomeSectionOrder(order);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showBackupSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.ytSurfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text(
                  'Cadangkan & Pulihkan',
                  style: TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Backup hanya berisi data lokal AnimeTube, tanpa password atau credential.',
                  style: TextStyle(color: AppTheme.ytTextSecondary),
                ),
              ),
              if (BackupFileService.isSupported) ...[
                ListTile(
                  leading: const Icon(
                    Icons.file_upload_outlined,
                    color: AppTheme.brandCyan,
                  ),
                  title: const Text(
                    'Simpan sebagai file backup',
                    style: TextStyle(color: AppTheme.ytTextPrimary),
                  ),
                  subtitle: const Text(
                    'Pilih folder tujuan melalui document picker Android.',
                    style: TextStyle(color: AppTheme.ytTextSecondary),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _exportBackupFile();
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.file_download_outlined,
                    color: AppTheme.brandCyan,
                  ),
                  title: const Text(
                    'Pulihkan dari file backup',
                    style: TextStyle(color: AppTheme.ytTextPrimary),
                  ),
                  subtitle: const Text(
                    'Pilih file .animetube-backup yang pernah disimpan.',
                    style: TextStyle(color: AppTheme.ytTextSecondary),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _restoreBackupFromFile();
                  },
                ),
              ],
              ListTile(
                leading: const Icon(
                  Icons.copy_all_outlined,
                  color: AppTheme.ytRed,
                ),
                title: const Text(
                  'Salin backup sebagai JSON',
                  style: TextStyle(color: AppTheme.ytTextPrimary),
                ),
                subtitle: const Text(
                  'Tempelkan ke catatan atau kirim ke perangkat baru.',
                  style: TextStyle(color: AppTheme.ytTextSecondary),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _copyBackup();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.settings_backup_restore,
                  color: AppTheme.ytRed,
                ),
                title: const Text(
                  'Pulihkan dari clipboard',
                  style: TextStyle(color: AppTheme.ytTextPrimary),
                ),
                subtitle: const Text(
                  'Salin seluruh JSON backup sebelum memilih opsi ini.',
                  style: TextStyle(color: AppTheme.ytTextSecondary),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _restoreBackupFromClipboard();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showWatchLaterSheet() {
    final list = _storage.getWatchLater();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.ytSurfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, scrollController) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Tonton Nanti (${list.length})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                      ),
                      if (list.isNotEmpty)
                        IconButton(
                          tooltip: 'Kosongkan semua',
                          icon: const Icon(Icons.delete_sweep_outlined),
                          onPressed: () async {
                            await _storage.clearWatchLater();
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                        ),
                      IconButton(
                        icon: const Icon(
                          Icons.close,
                          color: AppTheme.ytTextSecondary,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: list.isEmpty
                      ? const Center(
                          child: Text(
                            'Daftar Tonton Nanti kosong',
                            style: TextStyle(color: AppTheme.ytTextSecondary),
                          ),
                        )
                      : ListView.builder(
                          controller: scrollController,
                          itemCount: list.length,
                          itemBuilder: (context, index) {
                            final item = list[index];
                            return ListTile(
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: CachedNetworkImage(
                                  imageUrl: ImageHelper.getProxiedUrl(
                                    item.poster,
                                  ),
                                  width: 60,
                                  height: 40,
                                  fit: BoxFit.cover,
                                  errorWidget: (context, url, error) =>
                                      Container(
                                        color: AppTheme.ytSurface,
                                        width: 60,
                                        height: 40,
                                      ),
                                ),
                              ),
                              title: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.ytTextPrimary,
                                ),
                              ),
                              subtitle: Text(
                                item.provider.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.ytTextSecondary,
                                ),
                              ),
                              trailing: IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: AppTheme.ytTextSecondary,
                                ),
                                onPressed: () async {
                                  await _storage.toggleWatchLater(item);
                                  if (!ctx.mounted) return;
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '${item.title} dihapus dari Tonton Nanti',
                                      ),
                                    ),
                                  );
                                },
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        AnimeDetailScreen(item: item),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showLikedSheet() {
    final items = _storage.getLikedItems();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.ytSurfaceElevated,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            children: [
              ListTile(
                title: Text(
                  'Video yang Disukai (${items.length})',
                  style: const TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                trailing: IconButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  icon: const Icon(Icons.close),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: items.isEmpty
                    ? const Center(
                        child: Text(
                          'Like lama belum memiliki metadata.\nLike kembali episodenya agar muncul di sini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppTheme.ytTextSecondary),
                        ),
                      )
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (_, index) {
                          final item = items[index];
                          return ListTile(
                            leading: const Icon(Icons.thumb_up),
                            title: Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(item.provider.toUpperCase()),
                            trailing: const Icon(Icons.play_arrow),
                            onTap: () {
                              Navigator.pop(sheetContext);
                              final episodeId = item.directEpisodeId;
                              if (episodeId == null) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => WatchScreen(
                                    episodeSlug: episodeId,
                                    animeTitle: item.title,
                                    poster: item.poster,
                                    animeSlug: item.animeId,
                                    provider: item.provider,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPlaybackQueueSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.ytSurfaceElevated,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final queue = _storage.getPlaybackQueue();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.78,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.queue_play_next_rounded,
                      color: AppTheme.brandCyan,
                    ),
                    title: Text(
                      'Putar Berikutnya (${queue.length})',
                      style: const TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: const Text(
                      'Tahan ikon di kanan untuk mengubah urutan.',
                      style: TextStyle(color: AppTheme.ytTextSecondary),
                    ),
                    trailing: IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: queue.isEmpty
                        ? const Center(
                            child: Text(
                              'Belum ada episode dalam antrean.',
                              style: TextStyle(color: AppTheme.ytTextSecondary),
                            ),
                          )
                        : ReorderableListView.builder(
                            itemCount: queue.length,
                            onReorder: (oldIndex, newIndex) async {
                              await _storage.movePlaybackQueueItem(
                                oldIndex,
                                newIndex,
                              );
                              setSheetState(() {});
                            },
                            itemBuilder: (_, index) {
                              final item = queue[index];
                              return ListTile(
                                key: ValueKey(
                                  '${item.provider}::${item.directEpisodeId}',
                                ),
                                leading: CircleAvatar(
                                  backgroundColor: AppTheme.ytSurface,
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      color: AppTheme.ytTextPrimary,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${item.provider.toUpperCase()} • ${item.directEpisodeId}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  Navigator.push(
                                    this.context,
                                    MaterialPageRoute(
                                      builder: (_) => WatchScreen(
                                        episodeSlug: item.directEpisodeId!,
                                        animeTitle: item.title,
                                        poster: item.poster,
                                        animeSlug: item.animeId,
                                        provider: item.provider,
                                      ),
                                    ),
                                  );
                                },
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Hapus dari antrean',
                                      onPressed: () async {
                                        await _storage.removeFromPlaybackQueue(
                                          item.directEpisodeId!,
                                          provider: item.provider,
                                        );
                                        setSheetState(() {});
                                      },
                                      icon: const Icon(Icons.close, size: 20),
                                    ),
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: const Padding(
                                        padding: EdgeInsets.all(12),
                                        child: Icon(Icons.drag_handle),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  if (queue.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await _storage.clearPlaybackQueue();
                            setSheetState(() {});
                          },
                          icon: const Icon(Icons.delete_sweep_outlined),
                          label: const Text('Kosongkan Antrean'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allHistory = _storage.getHistory();
    final history = allHistory.where((item) {
      if (_onlyCurrentProvider && item.provider != widget.currentProvider) {
        return false;
      }
      return switch (_historyFilter) {
        'watching' => !item.isCompleted && item.watchedDurationSeconds > 0,
        'completed' => item.isCompleted,
        _ => true,
      };
    }).toList();
    if (_sortHistoryByTitle) {
      history.sort(
        (a, b) =>
            a.animeTitle.toLowerCase().compareTo(b.animeTitle.toLowerCase()),
      );
    }
    final watchLater = _storage.getWatchLater();
    final playbackQueue = _storage.getPlaybackQueue();
    final likedCount = _storage.getLikedIds().length;
    final serverCooldown = _apiService.serverCooldownSeconds;

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        AnimeGlassSurface(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          padding: const EdgeInsets.all(16),
          blurSigma: 10,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.ytRed.withValues(alpha: 0.16),
                      border: Border.all(
                        color: AppTheme.ytRed.withValues(alpha: 0.75),
                      ),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      size: 29,
                      color: AppTheme.ytRed,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Profil Lokal',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Koleksi dan progres tersimpan di perangkat',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.ytTextSecondary,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          AnimeProviders.byId(widget.currentProvider).name,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.brandCyan,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ProfileStat(
                    icon: Icons.play_circle_outline_rounded,
                    value: '${allHistory.length}',
                    label: 'Riwayat',
                  ),
                  _ProfileStat(
                    icon: Icons.check_circle_outline_rounded,
                    value:
                        '${allHistory.where((item) => item.isCompleted).length}',
                    label: 'Selesai',
                  ),
                  _ProfileStat(
                    icon: Icons.bookmark_border_rounded,
                    value: '${watchLater.length}',
                    label: 'Nanti',
                  ),
                  _ProfileStat(
                    icon: Icons.queue_play_next_rounded,
                    value: '${playbackQueue.length}',
                    label: 'Antrean',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Watch History Shelf (Riwayat)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Riwayat Tontonan',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ytTextPrimary,
                ),
              ),
              if (history.isNotEmpty)
                InkWell(
                  onTap: () async {
                    await _storage.clearHistory();
                  },
                  child: const Text(
                    'Hapus Riwayat',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.ytRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (allHistory.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final entry in const [
                  ('all', 'Semua'),
                  ('watching', 'Lanjut Nonton'),
                  ('completed', 'Selesai'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(entry.$2),
                      selected: _historyFilter == entry.$1,
                      onSelected: (_) =>
                          setState(() => _historyFilter = entry.$1),
                    ),
                  ),
                FilterChip(
                  label: const Text('Provider aktif'),
                  selected: _onlyCurrentProvider,
                  onSelected: (value) =>
                      setState(() => _onlyCurrentProvider = value),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('Urut judul'),
                  selected: _sortHistoryByTitle,
                  onSelected: (value) =>
                      setState(() => _sortHistoryByTitle = value),
                ),
              ],
            ),
          ),

        if (history.isNotEmpty)
          SizedBox(
            height: 160,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: history.length,
              itemBuilder: (context, index) {
                final item = history[index];
                return Container(
                  width: 160,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => WatchScreen(
                            episodeSlug: item.episodeId,
                            animeTitle: item.animeTitle,
                            poster: item.poster,
                            animeSlug: item.animeId,
                            provider: item.provider,
                          ),
                        ),
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 16:9 Thumbnail
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CachedNetworkImage(
                                  imageUrl: ImageHelper.getProxiedUrl(
                                    item.poster,
                                  ),
                                  fit: BoxFit.cover,
                                  errorWidget: (context, url, error) =>
                                      Container(
                                        color: AppTheme.ytSurface,
                                        child: const Icon(Icons.movie),
                                      ),
                                ),
                                // Local watch progress, without another API call.
                                Positioned(
                                  bottom: 0,
                                  left: 0,
                                  right: 0,
                                  child: Container(
                                    height: 3,
                                    color: AppTheme.ytBorder,
                                    child: FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: item.progress
                                          .clamp(0.0, 1.0)
                                          .toDouble(),
                                      child: Container(color: AppTheme.ytRed),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: Material(
                                    color: Colors.black.withValues(alpha: 0.7),
                                    shape: const CircleBorder(),
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () => _removeHistoryItem(item),
                                      child: const Padding(
                                        padding: EdgeInsets.all(6),
                                        child: Icon(
                                          Icons.close_rounded,
                                          size: 16,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.episodeTitle.isNotEmpty
                              ? item.episodeTitle
                              : item.animeTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                        Text(
                          item.animeTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.ytTextSecondary,
                          ),
                        ),
                        Text(
                          item.totalDurationSeconds > 0
                              ? '${_watchStatus(item)} • ${_formatDuration(item.watchedDurationSeconds)} / ${_formatDuration(item.totalDurationSeconds)}'
                              : _watchStatus(item),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: item.isCompleted
                                ? Colors.greenAccent
                                : AppTheme.ytTextTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              'Belum ada riwayat tontonan anime.',
              style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
            ),
          ),

        const Divider(height: 24),

        // Library Playlists / Quick Options
        ListTile(
          leading: const Icon(
            Icons.queue_play_next_rounded,
            color: AppTheme.brandCyan,
          ),
          title: const Text(
            'Putar Berikutnya',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: Text(
            '${playbackQueue.length} episode dalam antrean',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.ytTextSecondary,
            ),
          ),
          trailing: const Icon(
            Icons.chevron_right,
            color: AppTheme.ytTextSecondary,
          ),
          onTap: _showPlaybackQueueSheet,
        ),
        ListTile(
          leading: const Icon(
            Icons.watch_later_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text(
            'Tonton Nanti',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: Text(
            '${watchLater.length} video anime',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.ytTextSecondary,
            ),
          ),
          trailing: const Icon(
            Icons.chevron_right,
            color: AppTheme.ytTextSecondary,
          ),
          onTap: _showWatchLaterSheet,
        ),
        ListTile(
          leading: const Icon(
            Icons.thumb_up_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text(
            'Video yang Disukai',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: Text(
            '$likedCount episode disukai',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.ytTextSecondary,
            ),
          ),
          trailing: const Icon(
            Icons.chevron_right,
            color: AppTheme.ytTextSecondary,
          ),
          onTap: () {
            _showLikedSheet();
          },
        ),

        const Divider(height: 24),

        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(
            'Data Lokal',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppTheme.ytTextPrimary,
            ),
          ),
        ),
        ListTile(
          leading: const Icon(
            Icons.backup_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text(
            'Cadangkan & Pulihkan',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: const Text(
            'Pindahkan koleksi dan progress menggunakan backup JSON.',
            style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
          ),
          trailing: const Icon(
            Icons.chevron_right,
            color: AppTheme.ytTextSecondary,
          ),
          onTap: _showBackupSheet,
        ),

        const Divider(height: 24),

        // Settings & Provider Section
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(
            'Pengaturan Sumber & API',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppTheme.ytTextPrimary,
            ),
          ),
        ),

        ListTile(
          leading: const Icon(Icons.dns_outlined, color: AppTheme.ytRed),
          title: const Text(
            'Ganti Sumber Anime',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: Text(
            'Sedang aktif: ${AnimeProviders.byId(widget.currentProvider).name}',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.ytTextSecondary,
            ),
          ),
          trailing: const Icon(
            Icons.chevron_right,
            color: AppTheme.ytTextSecondary,
          ),
          onTap: () async {
            final selected = await showProviderPicker(
              context,
              currentProvider: widget.currentProvider,
            );
            if (selected == null || selected == widget.currentProvider) return;
            widget.onProviderChanged(selected);
            await _storage.setSelectedProvider(selected);
          },
        ),

        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.ytSurfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.ytBorder, width: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    color: Colors.greenAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Perlindungan Rate Limit (50 Req/Menit)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: AppTheme.ytTextPrimary,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: (serverCooldown > 0 ? Colors.orange : Colors.green)
                          .withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      serverCooldown > 0 ? 'JEDA ${serverCooldown}d' : 'AMAN',
                      style: TextStyle(
                        color: serverCooldown > 0
                            ? Colors.orangeAccent
                            : Colors.greenAccent,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: _apiService.usedRequestsInWindow / 45.0,
                backgroundColor: AppTheme.ytBackground,
                valueColor: AlwaysStoppedAnimation<Color>(
                  _apiService.usedRequestsInWindow > 35
                      ? Colors.orangeAccent
                      : Colors.greenAccent,
                ),
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Terpakai: ${_apiService.usedRequestsInWindow}/45 req (Window 60d)',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.ytTextSecondary,
                    ),
                  ),
                  Text(
                    'Sisa: ${_apiService.remainingRequests} req',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.greenAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '• Otomatis membatasi request & auto-delay jika mencapai batas\n• Cache aktif: ${_apiService.cacheSize} request (hemat kuota & respon instan)',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.ytTextTertiary,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),

        ListTile(
          leading: const Icon(
            Icons.downloading_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text(
            'Download Manager',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: const Text(
            'Lihat progress, jeda, lanjutkan, atau batalkan download.',
            style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const DownloadsScreen()),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.insights_rounded),
          title: const Text('Statistik nonton lokal'),
          subtitle: const Text('Waktu tonton dan episode selesai tanpa akun.'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _showWatchStats,
        ),
        ListTile(
          leading: const Icon(Icons.bookmarks_outlined),
          title: const Text('Bookmark waktu'),
          subtitle: Text(
            '${_storage.getPlaybackBookmarks().length} momen tersimpan',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _showBookmarks,
        ),
        ListTile(
          leading: const Icon(Icons.view_quilt_outlined),
          title: const Text('Atur urutan Beranda'),
          subtitle: const Text('Susun Lanjut Nonton, spotlight, dan feed.'),
          trailing: const Icon(Icons.drag_handle_rounded),
          onTap: _showHomeSectionOrder,
        ),
        ListTile(
          leading: const Icon(
            Icons.cleaning_services_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text(
            'Bersihkan Cache API',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: const Text(
            'Menghapus data sementara untuk mengambil konten segar',
            style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
          ),
          onTap: () {
            _apiService.clearCache();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Cache API berhasil dibersihkan!')),
            );
            setState(() {});
          },
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(
            Icons.skip_next_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text(
            'Autoplay episode berikutnya',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: const Text(
            'Aktif jika daftar episode sudah tersedia.',
            style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
          ),
          value: _storage.getAutoplayNext(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: _storage.setAutoplayNext,
        ),
        ListTile(
          leading: const Icon(
            Icons.timer_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Countdown episode berikutnya'),
          subtitle: Text(
            _storage.getNextEpisodeCountdown() == 0
                ? 'Langsung putar tanpa konfirmasi'
                : '${_storage.getNextEpisodeCountdown()} detik untuk membatalkan',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () async {
            final selected = await showDialog<int>(
              context: context,
              builder: (dialogContext) => SimpleDialog(
                title: const Text('Countdown autoplay'),
                children: [
                  for (final seconds in const [0, 3, 5, 10, 15])
                    ListTile(
                      title: Text(
                        seconds == 0 ? 'Tanpa countdown' : '$seconds detik',
                      ),
                      trailing: _storage.getNextEpisodeCountdown() == seconds
                          ? const Icon(Icons.check_rounded)
                          : null,
                      onTap: () => Navigator.pop(dialogContext, seconds),
                    ),
                ],
              ),
            );
            if (selected != null) {
              await _storage.setNextEpisodeCountdown(selected);
            }
          },
        ),
        ListTile(
          leading: const Icon(
            Icons.high_quality_rounded,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Kualitas stream default'),
          subtitle: Text(
            _storage.getPreferredQuality() == 'auto'
                ? 'Otomatis dari server'
                : _storage.getPreferredQuality(),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () async {
            final selected = await showDialog<String>(
              context: context,
              builder: (dialogContext) => SimpleDialog(
                title: const Text('Kualitas pilihan'),
                children: [
                  for (final quality in const [
                    'auto',
                    '360p',
                    '480p',
                    '720p',
                    '1080p',
                  ])
                    ListTile(
                      title: Text(quality == 'auto' ? 'Otomatis' : quality),
                      trailing: _storage.getPreferredQuality() == quality
                          ? const Icon(Icons.check_rounded)
                          : null,
                      onTap: () => Navigator.pop(dialogContext, quality),
                    ),
                ],
              ),
            );
            if (selected != null) await _storage.setPreferredQuality(selected);
          },
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(
            Icons.data_saver_on_rounded,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Mode hemat data'),
          subtitle: const Text(
            'Pilih kualitas terendah saat Auto dan kurangi cache gambar memori.',
          ),
          value: _storage.getDataSaverEnabled(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: _storage.setDataSaverEnabled,
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(
            Icons.wifi_rounded,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Download hanya melalui Wi-Fi'),
          subtitle: const Text(
            'Antrean menunggu Wi-Fi tanpa gagal atau memakai data seluler.',
          ),
          value: _storage.getWifiOnlyDownloads(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: _storage.setWifiOnlyDownloads,
        ),
        ListTile(
          leading: const Icon(
            Icons.replay_rounded,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Retry download otomatis'),
          subtitle: Text(
            '${_storage.getDownloadRetries()} kali dengan jeda bertahap',
          ),
          trailing: DropdownButton<int>(
            value: _storage.getDownloadRetries(),
            items: [
              for (var value = 0; value <= 5; value++)
                DropdownMenuItem(value: value, child: Text('$value')),
            ],
            onChanged: (value) {
              if (value != null) _storage.setDownloadRetries(value);
            },
          ),
        ),
        ListTile(
          leading: const Icon(
            Icons.low_priority_rounded,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Download bersamaan'),
          subtitle: const Text(
            'Batasi antrean agar perangkat tetap responsif.',
          ),
          trailing: DropdownButton<int>(
            value: _storage.getDownloadConcurrency(),
            items: [
              for (var value = 1; value <= 3; value++)
                DropdownMenuItem(value: value, child: Text('$value')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              await _storage.setDownloadConcurrency(value);
              await _apiService.configureDownloadPolicy();
            },
          ),
        ),
        ListTile(
          leading: const Icon(
            Icons.storage_rounded,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Sisa ruang minimum'),
          subtitle: Text(
            'Download baru ditahan jika ruang bebas kurang dari ${_storage.getMinimumFreeSpaceMb()} MB.',
          ),
          trailing: DropdownButton<int>(
            value: _storage.getMinimumFreeSpaceMb(),
            items: const [
              DropdownMenuItem(value: 256, child: Text('256 MB')),
              DropdownMenuItem(value: 512, child: Text('512 MB')),
              DropdownMenuItem(value: 1024, child: Text('1 GB')),
              DropdownMenuItem(value: 2048, child: Text('2 GB')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              await _storage.setMinimumFreeSpaceMb(value);
              await _apiService.configureDownloadPolicy();
            },
          ),
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(
            Icons.auto_delete_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Hapus download setelah selesai ditonton'),
          subtitle: const Text(
            'Opt-in: file episode dihapus saat progress mencapai 90%.',
          ),
          value: _storage.getAutoDeleteWatchedDownloads(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: _storage.setAutoDeleteWatchedDownloads,
        ),
        ListTile(
          leading: const Icon(
            Icons.text_fields_rounded,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Ukuran teks aplikasi'),
          subtitle: Slider(
            value: _storage.getTextScale(),
            min: 0.9,
            max: 1.3,
            divisions: 4,
            label: '${(_storage.getTextScale() * 100).round()}%',
            onChanged: _storage.setTextScale,
          ),
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(Icons.contrast_rounded),
          title: const Text('Kontras tinggi'),
          subtitle: const Text('Perjelas permukaan, garis, dan kontrol.'),
          value: _storage.getHighContrastEnabled(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: _storage.setHighContrastEnabled,
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(Icons.motion_photos_off_outlined),
          title: const Text('Kurangi animasi'),
          subtitle: const Text(
            'Mengurangi transisi untuk kenyamanan dan performa.',
          ),
          value: _storage.getReduceMotionEnabled(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: _storage.setReduceMotionEnabled,
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(Icons.touch_app_outlined),
          title: const Text('Target sentuh besar'),
          subtitle: const Text(
            'Memberi ruang lebih besar pada tombol dan pilihan.',
          ),
          value: _storage.getLargeTouchTargetsEnabled(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: _storage.setLargeTouchTargetsEnabled,
        ),
        ListTile(
          leading: const Icon(Icons.subtitles_outlined),
          title: const Text('Tampilan subtitle lokal'),
          subtitle: Text(
            'Ukuran ${(_storage.getSubtitleScale() * 100).round()}% • jeda ${_storage.getSubtitleDelayMs()} ms',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            builder: (sheetContext) => StatefulBuilder(
              builder: (context, setSheetState) => SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Tampilan Subtitle'),
                      ),
                      Slider(
                        value: _storage.getSubtitleScale(),
                        min: 0.8,
                        max: 1.8,
                        divisions: 10,
                        label:
                            '${(_storage.getSubtitleScale() * 100).round()}%',
                        onChanged: (value) async {
                          await _storage.setSubtitleScale(value);
                          setSheetState(() {});
                        },
                      ),
                      Slider(
                        value: _storage.getSubtitleDelayMs().toDouble(),
                        min: -5000,
                        max: 5000,
                        divisions: 20,
                        label: '${_storage.getSubtitleDelayMs()} ms',
                        onChanged: (value) async {
                          await _storage.setSubtitleDelayMs(value.round());
                          setSheetState(() {});
                        },
                      ),
                      Slider(
                        value: _storage.getSubtitleBackgroundOpacity(),
                        min: 0,
                        max: 1,
                        divisions: 10,
                        label:
                            'Latar ${(_storage.getSubtitleBackgroundOpacity() * 100).round()}%',
                        onChanged: (value) async {
                          await _storage.setSubtitleBackgroundOpacity(value);
                          setSheetState(() {});
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(
            Icons.restore_page_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Tawarkan pemulihan sesi terakhir'),
          subtitle: const Text(
            'Simpan halaman detail/player terakhir selama maksimal 7 hari.',
          ),
          value: _storage.getSessionRestoreEnabled(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: _storage.setSessionRestoreEnabled,
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(
            Icons.privacy_tip_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Lindungi tampilan sensitif'),
          subtitle: const Text(
            'Blokir screenshot dan preview aplikasi pada recent apps Android.',
          ),
          value: _storage.getPrivacyShieldEnabled(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: (enabled) async {
            await _storage.setPrivacyShieldEnabled(enabled);
            await PictureInPictureService().setPrivacyShield(enabled);
          },
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(
            Icons.picture_in_picture_alt_rounded,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text(
            'Picture-in-Picture otomatis',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: const Text(
            'Tampilkan mini player saat meninggalkan aplikasi dari layar tonton (Android 8+).',
            style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
          ),
          value: _storage.getPictureInPictureEnabled(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: (enabled) async {
            final pip = PictureInPictureService();
            if (enabled && !await pip.isSupported()) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Picture-in-Picture tidak didukung atau belum diizinkan perangkat ini.',
                  ),
                ),
              );
              return;
            }
            await _storage.setPictureInPictureEnabled(enabled);
            await pip.setEnabled(enabled);
          },
        ),
        SwitchListTile.adaptive(
          secondary: const Icon(
            Icons.notification_important_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text('Kontrol player di notifikasi'),
          subtitle: const Text(
            'Opt-in Android: Putar/Jeda/Berikutnya dari notification dan lock screen.',
          ),
          value: _storage.getMediaNotificationEnabled(),
          activeTrackColor: AppTheme.ytRed,
          onChanged: (enabled) async {
            await _storage.setMediaNotificationEnabled(enabled);
            if (!enabled) {
              await PictureInPictureService().clearMediaPlayback();
            }
          },
        ),
        ListTile(
          leading: const Icon(
            Icons.monitor_heart_outlined,
            color: AppTheme.ytTextPrimary,
          ),
          title: const Text(
            'Status & Diagnostik',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: Text(
            '${_providerHealthLabel(widget.currentProvider)} • ${_apiService.cacheHits} cache hit sesi ini',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.ytTextSecondary,
            ),
          ),
          trailing: const Icon(Icons.copy_outlined),
          onTap: _copyDiagnostics,
        ),

        const Divider(height: 24),

        // About & Creator Info
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'AnimeTube App v1.22.0',
                style: TextStyle(fontSize: 12, color: AppTheme.ytTextTertiary),
              ),
              SizedBox(height: 2),
              Text(
                'Powered by Sankavollerei REST Anime API • Desain YouTube Dark',
                style: TextStyle(fontSize: 11, color: AppTheme.ytTextTertiary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _ProfileStat({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 76),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: AppTheme.glassHighlight,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppTheme.glassBorder, width: 0.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppTheme.brandCyan),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ytTextPrimary,
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 9,
                  color: AppTheme.ytTextSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
