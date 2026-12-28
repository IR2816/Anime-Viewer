import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/anime_model.dart';
import '../screens/watch_screen.dart';
import '../theme/app_theme.dart';
import '../utils/image_helper.dart';

class ContinueWatchingShelf extends StatelessWidget {
  final List<WatchHistoryItem> items;

  const ContinueWatchingShelf({super.key, required this.items});

  String _formatDuration(int seconds) {
    final duration = Duration(seconds: seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours > 0) return '${hours}j ${minutes}m';
    return '${minutes}m';
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 14, bottom: 4),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        color: AppTheme.ytSurface,
        border: Border.symmetric(
          horizontal: BorderSide(color: AppTheme.ytBorder, width: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppTheme.brandCyan.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: AppTheme.brandCyan.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Icon(
                    Icons.play_circle_fill_rounded,
                    color: AppTheme.brandCyan,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lanjutkan Menonton',
                        style: TextStyle(
                          color: AppTheme.ytTextPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        'Progress tersimpan lokal',
                        style: TextStyle(
                          color: AppTheme.ytTextTertiary,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.brandCyan.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.brandCyan.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Text(
                    'LOKAL',
                    style: TextStyle(
                      color: AppTheme.brandCyan,
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 190,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                final progress = item.progress.clamp(0.0, 1.0).toDouble();
                return Semantics(
                  button: true,
                  label:
                      'Lanjutkan ${item.episodeTitle}, ${item.animeTitle}, ${(progress * 100).round()} persen',
                  child: Container(
                    width: 224,
                    decoration: BoxDecoration(
                      color: AppTheme.ytSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppTheme.ytBorder.withValues(alpha: 0.8),
                        width: 0.7,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => WatchScreen(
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
                            // Thumbnail
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (item.poster.trim().isEmpty)
                                    const ColoredBox(
                                      color: AppTheme.ytSurfaceElevated,
                                      child: Icon(
                                        Icons.movie_outlined,
                                        color: AppTheme.ytTextTertiary,
                                      ),
                                    )
                                  else
                                    CachedNetworkImage(
                                      memCacheWidth: ImageHelper.decodeWidth(
                                        context,
                                        240,
                                      ),
                                      fadeInDuration: ImageHelper.fadeDuration(
                                        context,
                                      ),
                                      imageUrl: ImageHelper.getProxiedUrl(
                                        item.poster,
                                      ),
                                      fit: BoxFit.cover,
                                      errorWidget: (_, _, _) => Container(
                                        color: AppTheme.ytSurfaceElevated,
                                        child: const Icon(
                                          Icons.movie_outlined,
                                          color: AppTheme.ytTextTertiary,
                                        ),
                                      ),
                                    ),
                                  // Bottom scrim
                                  const Positioned.fill(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.transparent,
                                            Color(0xAA080B12),
                                          ],
                                          stops: [0.5, 1.0],
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Play icon overlay
                                  const Center(
                                    child: Icon(
                                      Icons.play_circle_fill_rounded,
                                      size: 38,
                                      color: Color(0xCCFFFFFF),
                                    ),
                                  ),
                                  // Progress badge
                                  Positioned(
                                    right: 8,
                                    bottom: 8,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.75,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '${(progress * 100).round()}% • ${_formatDuration(item.watchedDurationSeconds)}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Progress bar
                            SizedBox(
                              height: 3,
                              child: LinearProgressIndicator(
                                value: progress,
                                color: AppTheme.brandCyan,
                                backgroundColor: AppTheme.ytBorder,
                              ),
                            ),

                            // Info section
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.episodeTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppTheme.ytTextPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.animeTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
