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
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppTheme.ytSurfaceElevated,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: AppTheme.ytBorder, width: 0.7),
                  ),
                  child: const Icon(
                    Icons.star_rounded,
                    color: AppTheme.ytRed,
                    size: 17,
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
                        'Judul populer dari sumber aktif',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppTheme.ytTextTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: AppTheme.brandCyan,
                  size: 20,
                ),
              ],
            ),
          ),

          SizedBox(
            height: 232,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: items.length > 10 ? 10 : items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return Container(
                  width: 144,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.ytBorder, width: 0.7),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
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
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: CachedNetworkImage(
                            imageUrl: ImageHelper.getProxiedUrl(item.poster),
                            width: 144,
                            height: 232,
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
                        ),

                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x14080B12),
                                  Colors.transparent,
                                  Color(0xF2080B12),
                                ],
                              ),
                            ),
                          ),
                        ),

                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppTheme.ytTextPrimary,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              '${index + 1}',
                              style: const TextStyle(
                                color: AppTheme.ytBackground,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),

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
                              const SizedBox(height: 2),
                              Text(
                                item.episodes != null
                                    ? 'Ep ${item.episodes}'
                                    : item.provider.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppTheme.brandCyan,
                                ),
                              ),
                            ],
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
