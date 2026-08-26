import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/anime_model.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../screens/anime_detail_screen.dart';
import '../utils/image_helper.dart';

class AnimeVideoCard extends StatelessWidget {
  final AnimeItem item;
  final VoidCallback? onTap;

  const AnimeVideoCard({super.key, required this.item, this.onTap});

  void _showMoreMenu(BuildContext context) {
    final storage = StorageService();
    final isSubscribed = storage.isSubscribed(
      item.animeId,
      provider: item.provider,
    );
    final inWatchLater = storage.isInWatchLater(
      item.animeId,
      provider: item.provider,
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.ytSurfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header with mini thumbnail and title
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: CachedNetworkImage(
                          imageUrl: ImageHelper.getProxiedUrl(item.poster),
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorWidget: (context, url, error) => Container(
                            width: 48,
                            height: 48,
                            color: AppTheme.ytSurface,
                            child: const Icon(Icons.broken_image, size: 20),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: AppTheme.ytTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${item.provider.toUpperCase()} • ${item.episodes != null ? 'Ep ${item.episodes}' : 'Anime'}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.ytTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: Icon(
                    inWatchLater
                        ? Icons.playlist_add_check
                        : Icons.watch_later_outlined,
                    color: inWatchLater
                        ? AppTheme.ytRed
                        : AppTheme.ytTextPrimary,
                  ),
                  title: Text(
                    inWatchLater
                        ? 'Hapus dari Tonton Nanti'
                        : 'Simpan ke Tonton Nanti',
                    style: TextStyle(
                      color: inWatchLater
                          ? AppTheme.ytRed
                          : AppTheme.ytTextPrimary,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await storage.toggleWatchLater(item);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            inWatchLater
                                ? 'Dihapus dari Tonton Nanti'
                                : 'Disimpan ke Tonton Nanti',
                          ),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: Icon(
                    isSubscribed
                        ? Icons.subscriptions
                        : Icons.subscriptions_outlined,
                    color: isSubscribed
                        ? AppTheme.ytRed
                        : AppTheme.ytTextPrimary,
                  ),
                  title: Text(
                    isSubscribed
                        ? 'Berhenti Mengikuti (Koleksi)'
                        : 'Ikuti / Simpan ke Koleksi',
                    style: TextStyle(
                      color: isSubscribed
                          ? AppTheme.ytRed
                          : AppTheme.ytTextPrimary,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await storage.toggleSubscription(item);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            isSubscribed
                                ? 'Dihapus dari Koleksi'
                                : 'Ditambahkan ke Koleksi',
                          ),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.info_outline,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text(
                    'Lihat Detail Lengkap',
                    style: TextStyle(color: AppTheme.ytTextPrimary),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => AnimeDetailScreen(item: item),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.share_outlined,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text(
                    'Bagikan',
                    style: TextStyle(color: AppTheme.ytTextPrimary),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Tautan disalin: ${item.title}')),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Generate duration / episode badge string
    String badgeText = '';
    if (item.episodes != null && item.episodes!.isNotEmpty) {
      badgeText = 'Ep ${item.episodes}';
    } else if (item.latestReleaseDate != null &&
        item.latestReleaseDate!.isNotEmpty) {
      badgeText = item.latestReleaseDate!;
    } else if (item.score != null && item.score!.isNotEmpty) {
      badgeText = '★ ${item.score}';
    } else {
      badgeText = 'HD';
    }

    // Subtitle metadata line
    List<String> metaParts = [];
    metaParts.add(item.provider.toUpperCase());
    if (item.episodes != null && item.episodes!.isNotEmpty) {
      metaParts.add('Ep ${item.episodes}');
    }
    if (item.releaseDay != null && item.releaseDay!.isNotEmpty) {
      metaParts.add(item.releaseDay!);
    }
    if (item.latestReleaseDate != null && item.latestReleaseDate!.isNotEmpty) {
      metaParts.add(item.latestReleaseDate!);
    }
    if (item.score != null && item.score!.isNotEmpty) {
      metaParts.add('★ ${item.score}');
    }

    final subtitleText = metaParts.join(' • ');

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      child: InkWell(
        onTap:
            onTap ??
            () {
              // If href points to an episode directly or anime detail, route smartly
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => AnimeDetailScreen(item: item),
                ),
              );
            },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 16:9 Thumbnail with Overlay Badge
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: ImageHelper.getProxiedUrl(item.poster),
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      color: AppTheme.ytSurface,
                      child: const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.ytRed,
                        ),
                      ),
                    ),
                    errorWidget: (context, url, error) => Container(
                      color: AppTheme.ytSurface,
                      child: const Center(
                        child: Icon(
                          Icons.movie_creation_outlined,
                          size: 40,
                          color: AppTheme.ytTextTertiary,
                        ),
                      ),
                    ),
                  ),

                  // Top Left Provider Tag
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        item.provider.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),

                  // Bottom Right Duration / Episode Badge
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Video Details Row (Avatar, Title, Subtitle, 3-dots)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Channel / Anime Avatar
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: AppTheme.ytSurfaceElevated,
                    backgroundImage: item.poster.isNotEmpty
                        ? CachedNetworkImageProvider(
                            ImageHelper.getProxiedUrl(item.poster),
                          )
                        : null,
                    child: item.poster.isEmpty
                        ? Text(
                            item.title.isNotEmpty ? item.title[0] : 'A',
                            style: const TextStyle(
                              color: AppTheme.ytRed,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 12),

                  // Title & Metadata
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ytTextPrimary,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.ytTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 3-Dots Action Button
                  IconButton(
                    icon: const Icon(
                      Icons.more_vert,
                      size: 20,
                      color: AppTheme.ytTextSecondary,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => _showMoreMenu(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
