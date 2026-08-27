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

    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 6, 14, 12),
            child: Row(
              children: [
                Icon(
                  Icons.play_circle_fill_rounded,
                  color: AppTheme.brandCyan,
                  size: 23,
                ),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Lanjutkan Menonton',
                    style: TextStyle(
                      color: AppTheme.ytTextPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                Text(
                  'LOKAL',
                  style: TextStyle(
                    color: AppTheme.ytTextTertiary,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 178,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                final progress = item.progress.clamp(0.0, 1.0).toDouble();
                return Container(
                  width: 220,
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppTheme.ytSurface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.ytBorder, width: 0.7),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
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
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CachedNetworkImage(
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
                                Positioned(
                                  right: 7,
                                  bottom: 7,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black87,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      '${(progress * 100).round()}% • ${_formatDuration(item.watchedDurationSeconds)}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    height: 3,
                                    color: AppTheme.ytBorder,
                                    child: FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: progress,
                                      child: Container(
                                        decoration: const BoxDecoration(
                                          gradient: AppTheme.brandGradient,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          item.episodeTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.ytTextPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
