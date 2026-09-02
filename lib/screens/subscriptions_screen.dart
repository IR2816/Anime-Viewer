import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../widgets/anime_video_card.dart';
import 'anime_detail_screen.dart';
import '../utils/image_helper.dart';

class SubscriptionsScreen extends StatefulWidget {
  final VoidCallback? onExploreTap;

  const SubscriptionsScreen({super.key, this.onExploreTap});

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen> {
  final _storage = StorageService();
  String? _selectedFolder;

  @override
  void initState() {
    super.initState();
    _storage.addListener(_onStorageUpdate);
  }

  @override
  void dispose() {
    _storage.removeListener(_onStorageUpdate);
    super.dispose();
  }

  void _onStorageUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _createFolder() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Folder koleksi baru'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 30,
          decoration: const InputDecoration(hintText: 'Contoh: Favorit Isekai'),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Buat'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    await _storage.createCollectionFolder(name);
    if (mounted) setState(() => _selectedFolder = name.trim());
  }

  @override
  Widget build(BuildContext context) {
    final subs = _storage.getSubscriptions();
    final folders = _storage.getCollectionFolders();
    if (_selectedFolder != null && !folders.containsKey(_selectedFolder)) {
      _selectedFolder = null;
    }
    final visibleItems = _selectedFolder == null
        ? subs
        : folders[_selectedFolder] ?? const [];

    if (subs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppTheme.ytSurfaceElevated,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.subscriptions_outlined,
                  size: 64,
                  color: AppTheme.ytRed,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Belum Ada Anime yang Diikuti',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ytTextPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Ikuti anime favorit Anda untuk mendapatkan notifikasi episode terbaru dan akses cepat di sini.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.ytTextSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: widget.onExploreTap,
                icon: const Icon(Icons.explore),
                label: const Text('Jelajahi Anime Sekarang'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.ytRed,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
          child: Row(
            children: [
              ChoiceChip(
                label: Text('Semua (${subs.length})'),
                selected: _selectedFolder == null,
                onSelected: (_) => setState(() => _selectedFolder = null),
              ),
              for (final entry in folders.entries) ...[
                const SizedBox(width: 7),
                InputChip(
                  label: Text('${entry.key} (${entry.value.length})'),
                  selected: _selectedFolder == entry.key,
                  onSelected: (_) =>
                      setState(() => _selectedFolder = entry.key),
                  onDeleted: () async {
                    await _storage.deleteCollectionFolder(entry.key);
                    if (mounted && _selectedFolder == entry.key) {
                      setState(() => _selectedFolder = null);
                    }
                  },
                ),
              ],
              const SizedBox(width: 7),
              ActionChip(
                avatar: const Icon(Icons.create_new_folder_outlined, size: 17),
                label: const Text('Folder baru'),
                onPressed: _createFolder,
              ),
            ],
          ),
        ),
        // Top Avatar Shelf (YouTube Subscriptions Bar)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: AppTheme.ytBorder, width: 0.5),
            ),
          ),
          child: SizedBox(
            height: 88,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: subs.length,
              itemBuilder: (context, index) {
                final item = subs[index];
                return Container(
                  width: 68,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(34),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => AnimeDetailScreen(item: item),
                        ),
                      );
                    },
                    child: Column(
                      children: [
                        Stack(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: AppTheme.ytSurfaceElevated,
                              backgroundImage: item.poster.isNotEmpty
                                  ? CachedNetworkImageProvider(
                                      ImageHelper.getProxiedUrl(item.poster),
                                    )
                                  : null,
                              child: item.poster.isEmpty
                                  ? Text(
                                      item.title.isNotEmpty
                                          ? item.title[0]
                                          : 'A',
                                      style: const TextStyle(
                                        color: AppTheme.ytRed,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    )
                                  : null,
                            ),
                            Positioned(
                              right: 2,
                              bottom: 2,
                              child: Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: AppTheme.ytRed,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppTheme.ytBackground,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),

        // Subscriptions List Feed
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Anime yang Diikuti (Koleksi)',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ytTextPrimary,
                ),
              ),
              Text(
                '${visibleItems.length} Seri',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.ytTextSecondary,
                ),
              ),
            ],
          ),
        ),

        if (visibleItems.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('Folder ini masih kosong.')),
          ),
        ...visibleItems.map(
          (item) => AnimeVideoCard(item: item, openAsSavedSeries: true),
        ),
      ],
    );
  }
}
