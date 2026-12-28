import 'package:flutter/material.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../services/storage_service.dart';
import 'downloads_screen.dart';

/// Read-only metadata browser: no poster or catalog requests, including on tap.
class LocalLibraryScreen extends StatelessWidget {
  const LocalLibraryScreen({super.key});
  void _showDetail(BuildContext context, AnimeItem item) {
    final storage = StorageService();
    final detail = storage.getDetailSnapshot(item.provider, item.animeId);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(item.title, style: Theme.of(context).textTheme.titleLarge),
              Text(
                'Salinan lokal • ${AnimeProviders.byId(item.provider).name}',
              ),
              const SizedBox(height: 16),
              Text(
                detail?.synopsis ??
                    'Detail belum pernah disimpan. Judul ini ada di koleksi lokal.',
              ),
              const SizedBox(height: 12),
              const Text(
                'Daftar ini tidak membuka stream. Putar video melalui Unduhan offline.',
              ),
              for (final episode in detail?.episodeList ?? <EpisodeItem>[])
                ListTile(
                  title: Text(episode.title),
                  subtitle: Text(_watchLabel(storage, episode, item.provider)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _watchLabel(
    StorageService storage,
    EpisodeItem episode,
    String provider,
  ) {
    for (final history in storage.getHistory()) {
      if (history.provider == provider &&
          history.episodeId == episode.episodeId) {
        return history.isCompleted
            ? 'Selesai ditonton'
            : 'Posisi terakhir: ${history.watchedDurationSeconds ~/ 60} menit';
      }
    }
    return 'Belum ditonton';
  }

  @override
  Widget build(BuildContext context) {
    final storage = StorageService();
    return Scaffold(
      appBar: AppBar(title: const Text('Perpustakaan offline')),
      body: AnimatedBuilder(
        animation: storage,
        builder: (context, _) {
          final items = <String, AnimeItem>{};
          for (final item in [
            ...storage.getSubscriptions(),
            ...storage.getWatchLater(),
          ]) {
            items['${item.provider}::${item.animeId}'] = item;
          }
          for (final detail in storage.getDetailSnapshots()) {
            items.putIfAbsent(
              '${detail.provider}::${detail.animeId}',
              () => AnimeItem(
                title: detail.title,
                poster: '',
                animeId: detail.animeId,
                provider: detail.provider,
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Koleksi dan detail tersimpan dapat dibaca tanpa API. Hanya video yang sudah diunduh dapat diputar offline.',
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const DownloadsScreen(offlineOnly: true),
                  ),
                ),
                icon: const Icon(Icons.offline_pin),
                label: const Text('Unduhan offline'),
              ),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Belum ada koleksi atau detail tersimpan.'),
                ),
              for (final item in items.values)
                ListTile(
                  leading: const Icon(Icons.book_outlined),
                  title: Text(item.title),
                  subtitle: Text(AnimeProviders.byId(item.provider).name),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showDetail(context, item),
                ),
            ],
          );
        },
      ),
    );
  }
}
