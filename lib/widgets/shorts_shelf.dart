import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/anime_model.dart';
import '../theme/app_theme.dart';
import '../screens/anime_detail_screen.dart';
import '../utils/image_helper.dart';

class ShortsShelf extends StatelessWidget {
  final List<AnimeItem> items;
  final String title;

  const ShortsShelf({
    super.key,
    required this.items,
    this.title = 'Pilihan Minggu Ini',
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 10),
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
                    color: AppTheme.brandPurple,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.local_fire_department_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ytTextPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const Text(
                        'Terpopuler dari sumber aktif',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppTheme.ytTextTertiary,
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
                    color: AppTheme.brandPurple.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.brandPurple.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Text(
                    'POPULER',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.brandPurple,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),

          SizedBox(
            height: 240,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: items.length > 10 ? 10 : items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final rankBg = switch (index) {
                  0 => AppTheme.brandGold,
                  1 => AppTheme.brandCyan,
                  2 => AppTheme.ytRed,
                  _ => AppTheme.glassChrome,
                };
                final rankFg = switch (index) {
                  0 || 1 => AppTheme.ytBackground,
                  2 => Colors.white,
                  _ => AppTheme.ytTextPrimary,
                };
                return Semantics(
                  button: true,
                  label: 'Peringkat ${index + 1}, ${item.title}',
                  child: Container(
                    width: 148,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: index == 0
                            ? AppTheme.brandGold.withValues(alpha: 0.45)
                            : AppTheme.ytBorder.withValues(alpha: 0.7),
                        width: index == 0 ? 1.0 : 0.8,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        // Poster
                        if (item.poster.trim().isEmpty)
                          const ColoredBox(
                            color: AppTheme.ytSurface,
                            child: SizedBox(
                              width: 148,
                              height: 240,
                              child: Icon(
                                Icons.movie_outlined,
                                color: AppTheme.ytTextTertiary,
                              ),
                            ),
                          )
                        else
                          CachedNetworkImage(
                            memCacheWidth: ImageHelper.decodeWidth(
                              context,
                              148,
                            ),
                            fadeInDuration: ImageHelper.fadeDuration(context),
                            imageUrl: ImageHelper.getProxiedUrl(item.poster),
                            width: 148,
                            height: 240,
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
                              child: const Icon(
                                Icons.movie,
                                color: AppTheme.ytTextTertiary,
                              ),
                            ),
                          ),

                        // Gradient overlay
                        const Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x22080B12),
                                  Colors.transparent,
                                  Color(0xF5080B12),
                                ],
                                stops: [0.0, 0.4, 1.0],
                              ),
                            ),
                          ),
                        ),

                        // Rank badge
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: rankBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${index + 1}',
                              style: TextStyle(
                                color: rankFg,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),

                        // Bottom info
                        Positioned(
                          left: 11,
                          right: 11,
                          bottom: 11,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.play_circle_rounded,
                                    size: 12,
                                    color: AppTheme.brandCyan,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      item.episodes != null
                                          ? 'Ep ${item.episodes}'
                                          : item.provider.toUpperCase(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: AppTheme.brandCyan,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Full-card ripple tap target
                        Positioned.fill(
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => AnimeDetailScreen(
                                      item: item,
                                      autoPlayFirstEpisode: true,
                                    ),
                                  ),
                                );
                              },
                            ),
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
