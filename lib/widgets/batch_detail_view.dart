import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../models/batch_download.dart';
import '../screens/downloads_screen.dart';
import '../screens/in_app_browser_screen.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/download_file_type.dart';
import '../utils/image_helper.dart';
import 'genre_links.dart';

/// Detail for download-only sources; never offers Watch or episode tracking.
class BatchDetailView extends StatefulWidget {
  final AnimeItem item;
  final AnimeDetail detail;
  const BatchDetailView({super.key, required this.item, required this.detail});

  @override
  State<BatchDetailView> createState() => _BatchDetailViewState();
}

class _BatchDetailViewState extends State<BatchDetailView> {
  String? _quality;

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
    await _copy(url);
  }

  Future<void> _open(BatchDownload link) async {
    if (kIsWeb) {
      await _copy(link.url);
      return;
    }

    var extension = downloadExtension(link.url, batch: true);
    if (extension == '.bin') {
      final selected = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Format file batch'),
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text(
                'Pilih hanya jika formatnya diketahui. Ini mengatur ekstensi nama file, bukan mengonversi isinya.',
              ),
            ),
            for (final choice in {
              '.bin': 'Belum diketahui (.bin)',
              '.rar': 'RAR',
              '.zip': 'ZIP',
              '.7z': '7z',
            }.entries)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, choice.key),
                child: Text(choice.value),
              ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      extension = selected;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InAppBrowserScreen(
          url: link.url,
          title: widget.detail.title,
          quality: link.quality,
          provider: widget.item.provider,
          episodeId: 'batch:${widget.item.animeId}',
          poster: widget.detail.poster,
          batchDownload: true,
          fileExtensionHint: extension,
          downloadVariant: link.url,
        ),
      ),
    );
  }

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          kIsWeb
              ? 'Tautan disalin. Gunakan APK untuk unduhan di dalam aplikasi.'
              : 'Tautan host disalin.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final storage = StorageService();
    final qualities = detail.batchDownloads.map((link) => link.quality).toSet();
    final links = detail.batchDownloads
        .where((link) => _quality == null || link.quality == _quality)
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail batch'),
        actions: [
          IconButton(
            tooltip: 'Download Manager',
            icon: const Icon(Icons.download_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DownloadsScreen()),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (detail.poster.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: CachedNetworkImage(
                imageUrl: ImageHelper.getProxiedUrl(detail.poster),
                memCacheWidth: ImageHelper.decodeWidth(context, 360),
                height: 190,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => const SizedBox(
                  height: 100,
                  child: Icon(Icons.folder_zip_outlined, size: 48),
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            '${AnimeProviders.byId(widget.item.provider).name} • Download batch',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Text(detail.title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            [
              detail.type,
              detail.status,
              if (detail.totalEpisodes != null)
                '${detail.totalEpisodes} episode',
              if (detail.score != null) 'Skor ${detail.score}',
            ].whereType<String>().join(' • '),
          ),
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: storage,
            builder: (context, _) {
              final saved = storage.isSubscribed(
                widget.item.animeId,
                provider: widget.item.provider,
              );
              return Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () async {
                    try {
                      await storage.toggleSubscription(widget.item);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Koleksi belum dapat disimpan.'),
                          ),
                        );
                      }
                    }
                  },
                  icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
                  label: Text(saved ? 'Tersimpan di Koleksi' : 'Simpan seri'),
                ),
              );
            },
          ),
          GenreLinks(genres: detail.genres, provider: widget.item.provider),
          if (detail.synopsis.isNotEmpty) ...[
            const SizedBox(height: 16),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Sinopsis'),
              children: [Text(detail.synopsis)],
            ),
          ],
          const SizedBox(height: 24),
          Text('Pilih unduhan', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'Sumber ini tidak menyediakan streaming. Pilih host, selesaikan halaman unduhan, lalu konfirmasi file. Arsip dibuka dengan aplikasi ekstraksi; tidak diekstrak otomatis.',
          ),
          const SizedBox(height: 12),
          if (qualities.length > 1)
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Semua'),
                  selected: _quality == null,
                  onSelected: (_) => setState(() => _quality = null),
                ),
                for (final quality in qualities)
                  ChoiceChip(
                    label: Text(quality),
                    selected: _quality == quality,
                    onSelected: (_) => setState(() => _quality = quality),
                  ),
              ],
            ),
          if (links.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('Sumber belum memberikan link batch yang valid.'),
            ),
          for (final link in links)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const Icon(
                  Icons.shield_outlined,
                  color: AppTheme.success,
                ),
                title: Text(link.host),
                subtitle: Text(
                  '${link.quality}\n${link.group}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                onTap: () => _open(link),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Buka di browser pilihan',
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      onPressed: () => _openExternal(link.url),
                      icon: const Icon(Icons.open_in_browser_rounded),
                    ),
                    IconButton(
                      tooltip: 'Salin link host',
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      onPressed: () => _copy(link.url),
                      icon: const Icon(Icons.copy_outlined),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
