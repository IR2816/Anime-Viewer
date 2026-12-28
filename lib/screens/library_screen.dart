import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../services/anime_api_service.dart';
import 'watch_screen.dart';
import 'anime_detail_screen.dart';
import 'downloads_screen.dart';
import 'settings_screen.dart';
import '../utils/image_helper.dart';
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
  int _profileSection = 0;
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

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        AnimeGlassSurface(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          padding: const EdgeInsets.all(16),
          blurSigma: 0,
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
                          'Ruang saya',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Cerita yang kamu ikuti, dalam satu tempat.',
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
                  IconButton(
                    tooltip: 'Buka Setelan',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SettingsScreen(
                          currentProvider: widget.currentProvider,
                          onProviderChanged: widget.onProviderChanged,
                        ),
                      ),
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
        if (_storage.shouldRemindBackup)
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Saatnya backup koleksi'),
            subtitle: const Text(
              'Buka Setelan → Cadangkan & Pulihkan untuk menyimpan salinan lokal.',
            ),
            trailing: IconButton(
              tooltip: 'Ingatkan 7 hari lagi',
              icon: const Icon(Icons.snooze),
              onPressed: _storage.snoozeBackupReminder,
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SettingsScreen(
                  currentProvider: widget.currentProvider,
                  onProviderChanged: widget.onProviderChanged,
                ),
              ),
            ),
          ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('Aktivitas')),
              ButtonSegment(value: 1, label: Text('Pustaka')),
            ],
            selected: {_profileSection},
            onSelectionChanged: (values) =>
                setState(() => _profileSection = values.first),
          ),
        ),
        if (_profileSection == 0) ...[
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
                                      color: Colors.black.withValues(
                                        alpha: 0.7,
                                      ),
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
        ],
        if (_profileSection == 1) ...[
          ListTile(
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.ytRed.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.downloading_rounded,
                color: AppTheme.ytRed,
                size: 20,
              ),
            ),
            title: const Text(
              'Download Manager',
              style: TextStyle(
                color: AppTheme.ytTextPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: const Text(
              'Lihat progress, jeda, lanjutkan, atau batalkan download.',
              style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DownloadsScreen()),
            ),
          ),
          ListTile(
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.brandPurple.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.insights_rounded,
                color: AppTheme.brandPurple,
                size: 20,
              ),
            ),
            title: const Text(
              'Statistik nonton lokal',
              style: TextStyle(
                color: AppTheme.ytTextPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: const Text(
              'Waktu tonton dan episode selesai tanpa akun.',
              style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _showWatchStats,
          ),
          ListTile(
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.brandGold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.bookmarks_rounded,
                color: AppTheme.brandGold,
                size: 20,
              ),
            ),
            title: const Text(
              'Bookmark waktu',
              style: TextStyle(
                color: AppTheme.ytTextPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              '${_storage.getPlaybackBookmarks().length} momen tersimpan',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.ytTextSecondary,
              ),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _showBookmarks,
          ),
          // Library Playlists / Quick Options
          ListTile(
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.brandCyan.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.queue_play_next_rounded,
                color: AppTheme.brandCyan,
                size: 20,
              ),
            ),
            title: const Text(
              'Putar Berikutnya',
              style: TextStyle(
                color: AppTheme.ytTextPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              '${playbackQueue.length} episode dalam antrean',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.ytTextSecondary,
              ),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.ytTextSecondary,
            ),
            onTap: _showPlaybackQueueSheet,
          ),
          ListTile(
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.brandGold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.watch_later_rounded,
                color: AppTheme.brandGold,
                size: 20,
              ),
            ),
            title: const Text(
              'Tonton Nanti',
              style: TextStyle(
                color: AppTheme.ytTextPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              '${watchLater.length} video anime',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.ytTextSecondary,
              ),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.ytTextSecondary,
            ),
            onTap: _showWatchLaterSheet,
          ),
          ListTile(
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.ytRed.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.favorite_rounded,
                color: AppTheme.ytRed,
                size: 20,
              ),
            ),
            title: const Text(
              'Video yang Disukai',
              style: TextStyle(
                color: AppTheme.ytTextPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              '$likedCount episode disukai',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.ytTextSecondary,
              ),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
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
          const Divider(height: 24),
        ],
        // About & Creator Info
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'AnimeTube App v1.23.0',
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
