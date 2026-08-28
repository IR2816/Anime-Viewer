import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../screens/anime_detail_screen.dart';
import '../screens/watch_screen.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/image_helper.dart';

class AnimeVideoCard extends StatelessWidget {
  final AnimeItem item;
  final VoidCallback? onTap;

  const AnimeVideoCard({super.key, required this.item, this.onTap});

  void _openDetail(BuildContext context) {
    final rawDirectEpisodeId = item.directEpisodeId?.trim();
    final directEpisodeId =
        rawDirectEpisodeId == null || rawDirectEpisodeId.isEmpty
        ? null
        : rawDirectEpisodeId;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => directEpisodeId == null
            ? AnimeDetailScreen(item: item, autoPlayFirstEpisode: true)
            : WatchScreen(
                episodeSlug: directEpisodeId,
                animeTitle: item.title,
                poster: item.poster,
                animeSlug: item.animeId != directEpisodeId
                    ? item.animeId
                    : null,
                provider: item.provider,
              ),
      ),
    );
  }

  Future<void> _toggleWatchLater(BuildContext context) async {
    final added = await StorageService().toggleWatchLater(item);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added ? 'Ditambahkan ke Tonton Nanti' : 'Dihapus dari Tonton Nanti',
          ),
        ),
      );
    }
  }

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

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: CachedNetworkImage(
                      imageUrl: ImageHelper.getProxiedUrl(item.poster),
                      width: 54,
                      height: 72,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(
                        width: 54,
                        height: 72,
                        color: AppTheme.ytSurface,
                        child: const Icon(Icons.movie_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.ytTextPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          AnimeProviders.byId(item.provider).name,
                          style: const TextStyle(
                            color: AppTheme.ytTextSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _MenuAction(
                icon: inWatchLater
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_outline_rounded,
                title: inWatchLater
                    ? 'Hapus dari Tonton Nanti'
                    : 'Simpan ke Tonton Nanti',
                active: inWatchLater,
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await _toggleWatchLater(context);
                },
              ),
              _MenuAction(
                icon: isSubscribed
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                title: isSubscribed
                    ? 'Hapus dari Koleksi'
                    : 'Tambahkan ke Koleksi',
                active: isSubscribed,
                onTap: () async {
                  Navigator.pop(sheetContext);
                  final added = await storage.toggleSubscription(item);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          added
                              ? 'Ditambahkan ke Koleksi'
                              : 'Dihapus dari Koleksi',
                        ),
                      ),
                    );
                  }
                },
              ),
              _MenuAction(
                icon: Icons.arrow_outward_rounded,
                title: 'Buka detail anime',
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openDetail(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _episodeLabel {
    final episodes = item.episodes?.trim();
    if (episodes != null && episodes.isNotEmpty) return 'EP $episodes';
    final score = item.score?.trim();
    if (score != null && score.isNotEmpty) return '★ $score';
    return 'ANIME';
  }

  String get _metadata {
    final parts = <String>[
      if (item.type?.trim().isNotEmpty == true) item.type!.trim(),
      if (item.status?.trim().isNotEmpty == true) item.status!.trim(),
      if (item.releaseDay?.trim().isNotEmpty == true) item.releaseDay!.trim(),
      if (item.latestReleaseDate?.trim().isNotEmpty == true)
        item.latestReleaseDate!.trim(),
    ];
    return parts.isEmpty ? 'Siap ditonton' : parts.take(2).join('  •  ');
  }

  @override
  Widget build(BuildContext context) {
    final provider = AnimeProviders.byId(item.provider);
    return Container(
      height: 170,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      decoration: BoxDecoration(
        color: AppTheme.ytSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.ytBorder, width: 0.7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap ?? () => _openDetail(context),
          child: Row(
            children: [
              SizedBox(
                width: 116,
                height: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CachedNetworkImage(
                      imageUrl: ImageHelper.getProxiedUrl(item.poster),
                      fit: BoxFit.cover,
                      placeholder: (_, _) => Container(
                        color: AppTheme.ytSurfaceElevated,
                        child: const Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.ytRed,
                          ),
                        ),
                      ),
                      errorWidget: (_, _, _) => Container(
                        color: AppTheme.ytSurfaceElevated,
                        child: const Icon(
                          Icons.movie_outlined,
                          color: AppTheme.ytTextTertiary,
                          size: 32,
                        ),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xCC080B12)],
                          stops: [0.55, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.ytRed,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _episodeLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.35,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 8, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.brandPurple.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                provider.name.toUpperCase(),
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.brandPurple,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.55,
                                ),
                              ),
                            ),
                          ),
                          if (provider.ageRestricted) ...[
                            const SizedBox(width: 5),
                            const Text(
                              '18+',
                              style: TextStyle(
                                color: AppTheme.brandGold,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 9),
                      Text(
                        item.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.ytTextPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          height: 1.28,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _metadata,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.ytTextSecondary,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(
                            Icons.play_circle_fill_rounded,
                            color: AppTheme.brandCyan,
                            size: 17,
                          ),
                          const SizedBox(width: 5),
                          const Expanded(
                            child: Text(
                              'Lihat detail',
                              style: TextStyle(
                                color: AppTheme.ytTextPrimary,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Opsi anime',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.more_horiz_rounded,
                              color: AppTheme.ytTextSecondary,
                              size: 21,
                            ),
                            onPressed: () => _showMoreMenu(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool active;
  final VoidCallback onTap;

  const _MenuAction({
    required this.icon,
    required this.title,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: (active ? AppTheme.ytRed : AppTheme.ytChipBackground)
              .withValues(alpha: active ? 0.14 : 1),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(
          icon,
          color: active ? AppTheme.ytRed : AppTheme.ytTextSecondary,
          size: 21,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: active ? AppTheme.ytRed : AppTheme.ytTextPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: AppTheme.ytTextTertiary,
      ),
      onTap: onTap,
    );
  }
}
