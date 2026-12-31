import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../screens/anime_detail_screen.dart';
import '../screens/watch_screen.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/image_helper.dart';
import 'anime_glass_surface.dart';

class AnimeVideoCard extends StatelessWidget {
  final AnimeItem item;
  final VoidCallback? onTap;
  final bool openAsSavedSeries;
  final String? badgeLabel;

  const AnimeVideoCard({
    super.key,
    required this.item,
    this.onTap,
    this.openAsSavedSeries = false,
    this.badgeLabel,
  });

  void _openDetail(BuildContext context) {
    final rawDirectEpisodeId = item.directEpisodeId?.trim();
    final directEpisodeId =
        rawDirectEpisodeId == null || rawDirectEpisodeId.isEmpty
        ? null
        : rawDirectEpisodeId;
    final hasSeparateSeries =
        item.animeId.trim().isNotEmpty && item.animeId != directEpisodeId;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AnimeProviders.byId(item.provider).downloadOnly ||
                (openAsSavedSeries && hasSeparateSeries)
            ? AnimeDetailScreen(item: item)
            : directEpisodeId == null
            ? AnimeDetailScreen(
                item: item,
                autoPlayFirstEpisode: !openAsSavedSeries,
              )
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

  void _openSeriesDetail(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AnimeDetailScreen(item: item)),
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
                      memCacheWidth: ImageHelper.decodeWidth(context, 54),
                      fadeInDuration: ImageHelper.fadeDuration(context),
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
                icon: Icons.folder_copy_outlined,
                title: 'Atur folder koleksi',
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showFolderPicker(context);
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
                  _openSeriesDetail(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showFolderPicker(BuildContext context) async {
    final storage = StorageService();
    final folders = storage.getCollectionFolders();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.folder_copy_outlined),
                title: Text('Folder Koleksi'),
                subtitle: Text('Pilih untuk menambah atau menghapus anime.'),
              ),
              if (folders.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('Buat folder dari tab Koleksi terlebih dahulu.'),
                )
              else
                ...folders.entries.map((entry) {
                  final selected = entry.value.any(
                    (saved) =>
                        saved.provider == item.provider &&
                        saved.animeId == item.animeId,
                  );
                  return CheckboxListTile(
                    value: selected,
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.key),
                    subtitle: Text('${entry.value.length} anime'),
                    onChanged: (_) async {
                      await storage.toggleItemInCollectionFolder(
                        entry.key,
                        item,
                      );
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                    },
                  );
                }),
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
    return parts.isEmpty
        ? (AnimeProviders.byId(item.provider).downloadOnly
              ? 'Unduhan batch'
              : 'Siap ditonton')
        : parts.take(2).join('  •  ');
  }

  @override
  Widget build(BuildContext context) {
    final provider = AnimeProviders.byId(item.provider);
    return AnimeGlassSurface(
      height:
          192 +
          (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(0.0, 28.0) *
              6,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      borderRadius: BorderRadius.circular(20),
      color: AppTheme.ytSurface,
      blurSigma: 0,
      border: Border.all(
        color: AppTheme.ytBorder.withValues(alpha: 0.6),
        width: 0.6,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap ?? () => _openDetail(context),
          onLongPress: () => _showMoreMenu(context),
          child: Row(
            children: [
              SizedBox(
                width: MediaQuery.sizeOf(context).width < 360 ? 96 : 116,
                height: double.infinity,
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
                        memCacheWidth: ImageHelper.decodeWidth(context, 116),
                        fadeInDuration: ImageHelper.fadeDuration(context),
                        imageUrl: ImageHelper.getProxiedUrl(item.poster),
                        httpHeaders: ImageHelper.httpHeadersForUrl(item.poster),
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
                      right: 8,
                      bottom: 8,
                      child: AnimeGlassSurface(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        color: AppTheme.glassChrome.withValues(alpha: 0.82),
                        borderRadius: BorderRadius.circular(9),
                        blurSigma: 0,
                        border: Border.all(
                          color: AppTheme.glassBorder,
                          width: 0.8,
                        ),
                        child: Text(
                          _episodeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.ytTextPrimary,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.35,
                          ),
                        ),
                      ),
                    ),
                    if (badgeLabel?.trim().isNotEmpty == true)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.ytRed,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: const [
                              BoxShadow(color: Colors.black45, blurRadius: 8),
                            ],
                          ),
                          child: Text(
                            badgeLabel!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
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
                                color: AppTheme.ytChipBackground,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                provider.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.ytTextSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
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
                          if (item.score != null &&
                              item.score!.trim().isNotEmpty &&
                              item.score != '0') ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.brandGold.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppTheme.brandGold.withValues(
                                    alpha: 0.35,
                                  ),
                                  width: 0.5,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 11,
                                    color: AppTheme.brandGold,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    item.score!,
                                    style: const TextStyle(
                                      color: AppTheme.brandGold,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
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
                          fontWeight: FontWeight.w700,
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
                          Icon(
                            provider.downloadOnly
                                ? Icons.folder_zip_outlined
                                : Icons.play_arrow_rounded,
                            color: provider.downloadOnly
                                ? AppTheme.brandCyan
                                : AppTheme.ytRed,
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              provider.downloadOnly
                                  ? 'Lihat batch'
                                  : 'Buka anime',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: provider.downloadOnly
                                    ? AppTheme.brandCyan
                                    : AppTheme.ytRed,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Opsi anime',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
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
