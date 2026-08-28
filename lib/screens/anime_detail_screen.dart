import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/anime_model.dart';
import '../theme/app_theme.dart';
import '../services/anime_api_service.dart';
import '../services/storage_service.dart';
import 'watch_screen.dart';
import '../widgets/anime_video_card.dart';
import '../utils/image_helper.dart';

class AnimeDetailScreen extends StatefulWidget {
  final AnimeItem item;
  final bool autoPlayFirstEpisode;

  const AnimeDetailScreen({
    super.key,
    required this.item,
    this.autoPlayFirstEpisode = false,
  });

  @override
  State<AnimeDetailScreen> createState() => _AnimeDetailScreenState();
}

class _AnimeDetailScreenState extends State<AnimeDetailScreen> {
  final _apiService = AnimeApiService();
  final _storage = StorageService();

  bool _isLoading = true;
  String? _errorMessage;
  AnimeDetail? _detail;
  String? _fallbackEpisodeId;
  String _episodeSearchQuery = '';

  @override
  void initState() {
    super.initState();
    if (widget.autoPlayFirstEpisode && _explicitEpisodeId != null) return;
    _fetchDetail();
  }

  String? get _explicitEpisodeId {
    final explicitValue = widget.item.directEpisodeId?.trim();
    return explicitValue == null || explicitValue.isEmpty
        ? null
        : explicitValue;
  }

  String? get _directEpisodeId {
    if (widget.autoPlayFirstEpisode && _explicitEpisodeId != null) {
      return _explicitEpisodeId;
    }
    final value = _fallbackEpisodeId;
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> _fetchDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _apiService.getDetailForProvider(
        widget.item.animeId,
        provider: widget.item.provider,
      );

      if (mounted) {
        setState(() {
          _detail = data;
          if (widget.autoPlayFirstEpisode && data.episodeList.isNotEmpty) {
            _fallbackEpisodeId = data.episodeList.first.episodeId;
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        if (widget.item.provider == 'nekopoi') {
          setState(() {
            _isLoading = false;
            _errorMessage = null;
            _fallbackEpisodeId = widget.item.animeId;
          });
          return;
        }
        setState(() {
          _isLoading = false;
          _errorMessage = AnimeApiService.readableError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final directEpisodeId = _directEpisodeId;
    if (directEpisodeId != null) {
      final animeSlug = widget.item.animeId != directEpisodeId
          ? widget.item.animeId
          : null;
      return WatchScreen(
        episodeSlug: directEpisodeId,
        animeTitle: widget.item.title,
        poster: widget.item.poster,
        animeSlug: animeSlug,
        provider: widget.item.provider,
      );
    }
    final isSubscribed = _storage.isSubscribed(
      widget.item.animeId,
      provider: widget.item.provider,
    );
    final inWatchLater = _storage.isInWatchLater(
      widget.item.animeId,
      provider: widget.item.provider,
    );

    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      appBar: AppBar(
        backgroundColor: AppTheme.ytBackground,
        title: Text(
          widget.item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: Icon(
              isSubscribed ? Icons.subscriptions : Icons.subscriptions_outlined,
              color: isSubscribed ? AppTheme.ytRed : AppTheme.ytTextPrimary,
            ),
            onPressed: () async {
              await _storage.toggleSubscription(widget.item);
              setState(() {});
            },
          ),
          IconButton(
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Tautan disalin: ${widget.item.title}')),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.ytRed),
            )
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: AppTheme.ytRed,
                      size: 48,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _fetchDetail,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Coba Lagi'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.ytRed,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              children: [
                // Anime-first hero: cinematic backdrop plus a portrait cover.
                SizedBox(
                  height: 260,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: ImageHelper.getProxiedUrl(
                          _detail?.poster.isNotEmpty == true
                              ? _detail!.poster
                              : widget.item.poster,
                        ),
                        fit: BoxFit.cover,
                        placeholder: (context, url) =>
                            Container(color: AppTheme.ytSurface),
                        errorWidget: (context, url, error) => Container(
                          color: AppTheme.ytSurface,
                          child: const Icon(Icons.movie),
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xC8080B12),
                              Color(0x9A111722),
                              Color(0xF2080B12),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 16,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              width: 92,
                              height: 132,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  width: 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.42),
                                    blurRadius: 18,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: CachedNetworkImage(
                                imageUrl: ImageHelper.getProxiedUrl(
                                  _detail?.poster.isNotEmpty == true
                                      ? _detail!.poster
                                      : widget.item.poster,
                                ),
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => const ColoredBox(
                                  color: AppTheme.ytSurfaceElevated,
                                  child: Icon(Icons.movie_outlined),
                                ),
                              ),
                            ),
                            const SizedBox(width: 15),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.ytRed,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        widget.item.provider.toUpperCase(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 8,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.65,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 9),
                                    Text(
                                      _detail?.title ?? widget.item.title,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                        height: 1.16,
                                        letterSpacing: -0.55,
                                      ),
                                    ),
                                    if (_detail?.japaneseTitle != null) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        _detail!.japaneseTitle!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: AppTheme.ytTextSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Action Controls
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Primary Watch Episode 1 Button
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            if (_detail != null &&
                                _detail!.episodeList.isNotEmpty) {
                              // Open first episode
                              final ep = _detail!.episodeList.first;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => WatchScreen(
                                    episodeSlug: ep.episodeId,
                                    animeTitle: _detail!.title,
                                    poster: _detail!.poster,
                                    animeSlug: widget.item.animeId,
                                    provider: widget.item.provider,
                                  ),
                                ),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Belum ada episode yang tersedia',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.play_arrow, size: 24),
                          label: const Text(
                            'Mulai Tonton Sekarang',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.ytRed,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Quick Action Row (Koleksi, Tonton Nanti, Share)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildButtonAction(
                            icon: isSubscribed
                                ? Icons.subscriptions
                                : Icons.subscriptions_outlined,
                            label: isSubscribed ? 'Mengikuti' : 'Koleksi',
                            isActive: isSubscribed,
                            onTap: () async {
                              await _storage.toggleSubscription(widget.item);
                              setState(() {});
                            },
                          ),
                          _buildButtonAction(
                            icon: inWatchLater
                                ? Icons.playlist_add_check
                                : Icons.watch_later_outlined,
                            label: inWatchLater ? 'Tersimpan' : 'Nanti',
                            isActive: inWatchLater,
                            onTap: () async {
                              await _storage.toggleWatchLater(widget.item);
                              setState(() {});
                            },
                          ),
                          _buildButtonAction(
                            icon: Icons.share_outlined,
                            label: 'Bagikan',
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Tautan disalin: ${widget.item.title}',
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Metadata Chips
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (_detail?.score != null)
                            _buildBadge(
                              Icons.star,
                              'Skor ${_detail!.score}',
                              Colors.amber,
                            ),
                          if (_detail?.status != null)
                            _buildBadge(
                              Icons.check_circle_outline,
                              _detail!.status!,
                              Colors.greenAccent,
                            ),
                          if (_detail?.totalEpisodes != null)
                            _buildBadge(
                              Icons.video_library_outlined,
                              '${_detail!.totalEpisodes} Ep',
                              Colors.blueAccent,
                            ),
                          if (_detail?.type != null)
                            _buildBadge(
                              Icons.category_outlined,
                              _detail!.type!,
                              Colors.purpleAccent,
                            ),
                          if (_detail?.studio != null)
                            _buildBadge(
                              Icons.business,
                              _detail!.studio!,
                              Colors.orangeAccent,
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Synopsis Section
                      const Text(
                        'Sinopsis',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.ytTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _detail?.synopsis.isNotEmpty == true
                            ? _detail!.synopsis
                            : 'Tidak ada sinopsis tersedia.',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppTheme.ytTextSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Genres List
                      if (_detail != null && _detail!.genres.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _detail!.genres.map((g) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.ytSurfaceElevated,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppTheme.ytBorder,
                                  width: 0.5,
                                ),
                              ),
                              child: Text(
                                g,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.ytTextPrimary,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Episodes Header & Filter Box
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Daftar Episode (${_detail?.episodeList.length ?? 0})',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.ytTextPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Episode search/filter input
                      if (_detail != null && _detail!.episodeList.length > 8)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: AppTheme.ytSurfaceElevated,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: TextField(
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                            decoration: const InputDecoration(
                              hintText:
                                  'Cari nomor episode (misal: 1, 10, 12)...',
                              hintStyle: TextStyle(
                                color: AppTheme.ytTextTertiary,
                                fontSize: 12,
                              ),
                              border: InputBorder.none,
                              icon: Icon(
                                Icons.search,
                                size: 18,
                                color: AppTheme.ytTextSecondary,
                              ),
                            ),
                            onChanged: (val) {
                              setState(
                                () => _episodeSearchQuery = val
                                    .trim()
                                    .toLowerCase(),
                              );
                            },
                          ),
                        ),

                      // Episodes List Items
                      if (_detail != null && _detail!.episodeList.isNotEmpty)
                        ..._detail!.episodeList
                            .where((ep) {
                              if (_episodeSearchQuery.isEmpty) return true;
                              return ep.title.toLowerCase().contains(
                                    _episodeSearchQuery,
                                  ) ||
                                  (ep.eps != null &&
                                      ep.eps.toString() == _episodeSearchQuery);
                            })
                            .map((ep) {
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  color: AppTheme.ytSurface,
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: AppTheme.ytBorder,
                                    width: 0.7,
                                  ),
                                ),
                                child: ListTile(
                                  leading: Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: AppTheme.ytSurfaceElevated,
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: AppTheme.ytBorder,
                                        width: 0.7,
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        ep.eps != null ? '${ep.eps}' : 'Ep',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.ytRed,
                                        ),
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    ep.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: AppTheme.ytTextPrimary,
                                    ),
                                  ),
                                  subtitle: Text(
                                    ep.date ?? 'Tersedia',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.ytTextSecondary,
                                    ),
                                  ),
                                  trailing: const Icon(
                                    Icons.play_circle_fill_rounded,
                                    color: AppTheme.brandCyan,
                                    size: 28,
                                  ),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => WatchScreen(
                                          episodeSlug: ep.episodeId,
                                          animeTitle: _detail!.title,
                                          poster: _detail!.poster,
                                          animeSlug: widget.item.animeId,
                                          provider: widget.item.provider,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              );
                            })
                      else
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: Text(
                              'Belum ada episode.',
                              style: TextStyle(color: AppTheme.ytTextSecondary),
                            ),
                          ),
                        ),

                      const SizedBox(height: 24),

                      // Recommendations Section
                      if (_detail != null &&
                          _detail!.recommendedAnimeList.isNotEmpty) ...[
                        const Text(
                          'Anime Rekomendasi Serupa',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._detail!.recommendedAnimeList.map(
                          (rec) => AnimeVideoCard(item: rec),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.ytSurfaceElevated,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppTheme.ytTextPrimary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildButtonAction({
    required IconData icon,
    required String label,
    bool isActive = false,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Icon(
              icon,
              color: isActive ? AppTheme.ytRed : AppTheme.ytTextPrimary,
              size: 22,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                color: isActive ? AppTheme.ytRed : AppTheme.ytTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
