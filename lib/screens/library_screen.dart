import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/anime_model.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../services/anime_api_service.dart';
import 'watch_screen.dart';
import 'anime_detail_screen.dart';
import '../utils/image_helper.dart';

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

  String _watchStatus(WatchHistoryItem item) {
    if (item.isCompleted) return 'Selesai ditonton';
    if (item.watchedDurationSeconds == 0) return 'Belum mulai';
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
                      Text(
                        'Tonton Nanti (${list.length})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.ytTextPrimary,
                        ),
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

  @override
  Widget build(BuildContext context) {
    final history = _storage.getHistory();
    final watchLater = _storage.getWatchLater();
    final likedCount = _storage.getLikedIds().length;
    final serverCooldown = _apiService.serverCooldownSeconds;

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        // User Profile Header (YouTube You Style)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: AppTheme.ytRed,
                child: const Icon(Icons.person, size: 36, color: Colors.white),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Anime Enthusiast',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ytTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '@animetube_user • Premium Viewer',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.ytTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.ytChipBackground,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Provider: ${widget.currentProvider.toUpperCase()}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.ytRed,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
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
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '$likedCount episode tersimpan di daftar disukai',
                ),
              ),
            );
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
            'Ganti Provider API',
            style: TextStyle(color: AppTheme.ytTextPrimary),
          ),
          subtitle: Text(
            'Sedang aktif: ${widget.currentProvider.toUpperCase()}',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.ytTextSecondary,
            ),
          ),
          trailing: DropdownButton<String>(
            value: widget.currentProvider,
            dropdownColor: AppTheme.ytSurfaceElevated,
            underline: const SizedBox.shrink(),
            style: const TextStyle(color: AppTheme.ytTextPrimary, fontSize: 13),
            items: const [
              DropdownMenuItem(value: 'otakudesu', child: Text('Otakudesu')),
              DropdownMenuItem(value: 'samehadaku', child: Text('Samehadaku')),
              DropdownMenuItem(value: 'donghua', child: Text('Donghua Hub')),
            ],
            onChanged: (val) {
              if (val != null) {
                widget.onProviderChanged(val);
                _storage.setSelectedProvider(val);
              }
            },
          ),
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

        const Divider(height: 24),

        // About & Creator Info
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'AnimeTube App v1.1.0',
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
