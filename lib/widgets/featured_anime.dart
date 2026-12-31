import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../screens/anime_detail_screen.dart';
import '../screens/watch_screen.dart';
import '../theme/app_theme.dart';
import '../utils/image_helper.dart';

/// Hero banner — uses the existing feed; selecting a feature never prefetches a detail.
class FeaturedAnime extends StatelessWidget {
  final AnimeItem item;
  const FeaturedAnime({super.key, required this.item});

  void _open(BuildContext context) {
    final episode = item.directEpisodeId;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AnimeProviders.byId(item.provider).downloadOnly ||
                episode == null ||
                episode.isEmpty
            ? AnimeDetailScreen(item: item, autoPlayFirstEpisode: true)
            : WatchScreen(
                episodeSlug: episode,
                animeTitle: item.title,
                poster: item.poster,
                animeSlug: item.animeId == episode ? null : item.animeId,
                provider: item.provider,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bannerHeight = (screenWidth * 9 / 16).clamp(200.0, 380.0);
    final isDownloadOnly = AnimeProviders.byId(item.provider).downloadOnly;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            // Poster background
            Positioned.fill(
              child: item.poster.isEmpty
                  ? Container(
                      color: AppTheme.ytSurfaceElevated,
                      child: const Center(
                        child: Icon(
                          Icons.movie_outlined,
                          size: 56,
                          color: AppTheme.ytTextTertiary,
                        ),
                      ),
                    )
                  : CachedNetworkImage(
                      memCacheWidth: ImageHelper.decodeWidth(
                        context,
                        screenWidth,
                      ),
                      fadeInDuration: ImageHelper.fadeDuration(context),
                      imageUrl: ImageHelper.getProxiedUrl(item.poster),
                      httpHeaders: ImageHelper.httpHeadersForUrl(item.poster),
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: bannerHeight,
                      placeholder: (_, _) =>
                          Container(color: AppTheme.ytSurfaceElevated),
                      errorWidget: (_, _, _) => Container(
                        color: AppTheme.ytSurfaceElevated,
                        child: const Icon(
                          Icons.movie_outlined,
                          size: 40,
                          color: AppTheme.ytTextTertiary,
                        ),
                      ),
                    ),
            ),

            // Top gradient (subtle vignette)
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.28, 0.55, 1.0],
                    colors: [
                      Color(0x99080B12),
                      Colors.transparent,
                      Color(0xCC080B12),
                      Color(0xFF080B12),
                    ],
                  ),
                ),
              ),
            ),

            // Tap feedback across banner area
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(onTap: () => _open(context)),
              ),
            ),

            // Top row: label + provider badge
            Positioned(
              top: 14,
              left: 16,
              right: 16,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.ytRed,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'SOROTAN',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.glassChrome,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.glassBorder),
                    ),
                    child: Text(
                      AnimeProviders.byId(item.provider).name,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ytTextSecondary,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Bottom info
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                80 + bannerHeight * 0.12,
                16,
                18,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Title
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.6,
                      height: 1.2,
                      color: Colors.white,
                      shadows: [
                        Shadow(color: Color(0x99000000), blurRadius: 8),
                      ],
                    ),
                  ),

                  if (item.episodes?.isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.play_circle_outline_rounded,
                          size: 14,
                          color: AppTheme.brandCyan,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Episode ${item.episodes}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.brandCyan,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Action buttons
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _open(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.ytRed,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        icon: Icon(
                          isDownloadOnly
                              ? Icons.folder_zip_outlined
                              : Icons.play_arrow_rounded,
                          size: 22,
                        ),
                        label: Text(isDownloadOnly ? 'Lihat Batch' : 'Tonton'),
                      ),
                      if (!isDownloadOnly)
                        OutlinedButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AnimeDetailScreen(
                                item: item,
                                autoPlayFirstEpisode: false,
                              ),
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(
                              color: Colors.white54,
                              width: 1.2,
                            ),
                            minimumSize: const Size(48, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Detail',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                    ],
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
