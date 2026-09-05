import 'package:flutter/material.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../widgets/anime_video_card.dart';

class SubscriptionsScreen extends StatefulWidget {
  final VoidCallback? onExploreTap;
  const SubscriptionsScreen({super.key, this.onExploreTap});
  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen> {
  final _storage = StorageService();
  final _search = TextEditingController();
  String? _folder;
  String? _provider;
  bool _alphabetical = false;
  bool _newOnly = false;

  @override
  void initState() {
    super.initState();
    _storage.addListener(_update);
  }

  void _update() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _storage.removeListener(_update);
    _search.dispose();
    super.dispose();
  }

  Future<void> _createFolder() async {
    var draft = '';
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Folder baru'),
        content: TextField(
          autofocus: true,
          maxLength: 30,
          onChanged: (value) => draft = value,
          decoration: const InputDecoration(hintText: 'Contoh: Akhir pekan'),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, draft),
            child: const Text('Buat'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    await _storage.createCollectionFolder(name);
    if (mounted) setState(() => _folder = name.trim());
  }

  Future<void> _deleteFolder(String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Hapus folder "$name"?'),
        content: const Text('Anime yang diikuti tetap ada di koleksi utama.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus folder'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _storage.deleteCollectionFolder(name);
    if (mounted) setState(() => _folder = null);
  }

  Future<void> _remove(AnimeItem item, String? folder) async {
    if (folder == null) {
      if (_storage.isSubscribed(item.animeId, provider: item.provider)) {
        await _storage.toggleSubscription(item);
      }
    } else {
      await _storage.toggleItemInCollectionFolder(folder, item);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          folder == null
              ? 'Anime dihapus dari koleksi.'
              : 'Anime dikeluarkan dari folder.',
        ),
        action: SnackBarAction(
          label: 'Urungkan',
          onPressed: () async {
            if (folder == null) {
              if (!_storage.isSubscribed(
                item.animeId,
                provider: item.provider,
              )) {
                await _storage.toggleSubscription(item);
              }
            } else {
              final items = _storage.getCollectionFolders()[folder];
              if (items != null &&
                  !items.any(
                    (saved) =>
                        saved.animeId == item.animeId &&
                        saved.provider == item.provider,
                  )) {
                await _storage.toggleItemInCollectionFolder(folder, item);
              }
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subscriptions = _storage.getSubscriptions();
    final folders = _storage.getCollectionFolders();
    final selectedFolder = folders.containsKey(_folder) ? _folder : null;
    final source = selectedFolder == null
        ? subscriptions
        : folders[selectedFolder]!;
    final providers = source.map((item) => item.provider).toSet().toList()
      ..sort();
    final query = _search.text.trim().toLowerCase();
    final items = source
        .where(
          (item) =>
              item.title.toLowerCase().contains(query) &&
              (_provider == null || item.provider == _provider) &&
              (!_newOnly ||
                  _storage.getNewEpisodeCount(item.provider, item.animeId) > 0),
        )
        .toList();
    if (_alphabetical) {
      items.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    }

    return CustomScrollView(
      key: const PageStorageKey('collection'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'RUANG ANIME KAMU',
                  style: TextStyle(
                    color: AppTheme.brandCyan,
                    fontSize: 10,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Koleksi',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${subscriptions.length} anime diikuti · ${folders.length} folder',
                  style: const TextStyle(color: AppTheme.ytTextSecondary),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Cari di koleksi ini',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Bersihkan pencarian',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => _search.clear()),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('Semua'),
                      selected: selectedFolder == null,
                      onSelected: (_) => setState(() {
                        _folder = null;
                        _provider = null;
                      }),
                    ),
                    for (final entry in folders.entries)
                      InputChip(
                        label: Text('${entry.key} (${entry.value.length})'),
                        selected: selectedFolder == entry.key,
                        onSelected: (_) => setState(() {
                          _folder = entry.key;
                          _provider = null;
                        }),
                        onDeleted: () => _deleteFolder(entry.key),
                      ),
                    ActionChip(
                      label: const Text('Folder baru'),
                      avatar: const Icon(
                        Icons.create_new_folder_outlined,
                        size: 18,
                      ),
                      onPressed: _createFolder,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilterChip(
                      label: const Text('Episode baru'),
                      selected: _newOnly,
                      onSelected: (value) => setState(() => _newOnly = value),
                    ),
                    FilterChip(
                      label: const Text('Judul A–Z'),
                      selected: _alphabetical,
                      onSelected: (value) =>
                          setState(() => _alphabetical = value),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Filter sumber',
                      initialValue: _provider ?? '',
                      onSelected: (value) => setState(
                        () => _provider = value.isEmpty ? null : value,
                      ),
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: '',
                          child: Text('Semua sumber'),
                        ),
                        for (final provider in providers)
                          PopupMenuItem(
                            value: provider,
                            child: Text(AnimeProviders.byId(provider).name),
                          ),
                      ],
                      child: Chip(
                        avatar: const Icon(Icons.tune_rounded, size: 18),
                        label: Text(
                          _provider == null
                              ? 'Semua sumber'
                              : AnimeProviders.byId(_provider!).name,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '${items.length} anime · geser ke kiri untuk menghapus',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.ytTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (items.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  const Icon(
                    Icons.auto_stories_outlined,
                    size: 48,
                    color: AppTheme.brandPurple,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    source.isEmpty
                        ? 'Rak ini masih kosong'
                        : 'Tidak ada anime yang cocok',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Simpan favoritmu atau atur filter untuk menemukannya kembali.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.ytTextSecondary),
                  ),
                  const SizedBox(height: 16),
                  if (source.isEmpty)
                    FilledButton.tonalIcon(
                      onPressed: widget.onExploreTap,
                      icon: const Icon(Icons.explore_outlined),
                      label: const Text('Jelajahi anime'),
                    )
                  else
                    TextButton(
                      onPressed: () => setState(() {
                        _search.clear();
                        _provider = null;
                        _newOnly = false;
                      }),
                      child: const Text('Reset filter'),
                    ),
                ],
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final count = _storage.getNewEpisodeCount(
                item.provider,
                item.animeId,
              );
              return Dismissible(
                key: ValueKey(
                  '$selectedFolder::${item.provider}::${item.animeId}',
                ),
                direction: DismissDirection.endToStart,
                // Keep the row mounted until storage has completed its write.
                confirmDismiss: (_) async {
                  await _remove(item, selectedFolder);
                  return false;
                },
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 28),
                  color: AppTheme.ytRedDark,
                  child: const Icon(Icons.delete_outline),
                ),
                child: AnimeVideoCard(
                  item: item,
                  openAsSavedSeries: true,
                  badgeLabel: count > 0 ? '$count EP BARU' : null,
                ),
              );
            },
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}
