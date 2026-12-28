import 'package:flutter/material.dart';

import '../utils/episode_order.dart';

import 'package:cached_network_image/cached_network_image.dart';

import '../models/anime_model.dart';
import '../models/anime_provider.dart';
import '../widgets/batch_detail_view.dart';
import '../theme/app_theme.dart';
import '../services/anime_api_service.dart';
import '../services/storage_service.dart';
import 'watch_screen.dart';
import '../widgets/anime_video_card.dart';
import '../widgets/genre_links.dart';
import '../utils/image_helper.dart';
import '../models/jikan_anime_info.dart';
import '../widgets/jikan_info_modal.dart';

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
  String _episodeFilter = 'all';
  bool _episodeDescending = false;
  JikanAnimeInfo? _jikanInfo;
  bool _isLoadingJikan = false;

  WatchHistoryItem? _historyFor(String episodeId) {
    for (final item in _storage.getHistory()) {
      if (item.provider == widget.item.provider &&
          item.episodeId == episodeId) {
        return item;
      }
    }
    return null;
  }

  EpisodeItem? get _suggestedEpisode {
    final episodes = episodesOldestFirst(_detail?.episodeList ?? []);
    if (episodes.isEmpty) return null;
    final byId = {for (final episode in episodes) episode.episodeId: episode};
    for (final history in _storage.getHistory()) {
      if (history.provider == widget.item.provider &&
          history.animeId == widget.item.animeId &&
          !history.isCompleted &&
          history.watchedDurationSeconds > 0 &&
          byId.containsKey(history.episodeId)) {
        return byId[history.episodeId];
      }
    }
    return episodes.firstWhere(
      (episode) => _historyFor(episode.episodeId)?.isCompleted != true,
      orElse: () => episodes.first,
    );
  }

  Future<void> _openSuggestedEpisode() async {
    final episode = _suggestedEpisode;
    if (episode == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WatchScreen(
          episodeSlug: episode.episodeId,
          animeTitle: _detail?.title ?? widget.item.title,
          poster: _detail?.poster ?? widget.item.poster,
          animeSlug: widget.item.animeId,
          provider: widget.item.provider,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  String _formatWatchPosition(int seconds) {
    final value = Duration(seconds: seconds);
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final remainder = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return value.inHours > 0
        ? '${value.inHours}:$minutes:$remainder'
        : '$minutes:$remainder';
  }

  String _episodeSubtitle(EpisodeItem episode, WatchHistoryItem? history) {
    final availability = episode.date ?? 'Tersedia';
    if (history == null) return availability;
    if (history.isCompleted) return '$availability • Selesai ditonton';
    if (history.watchedDurationSeconds > 0) {
      final percent = (history.progress * 100).round();
      return '$availability • Lanjut ${_formatWatchPosition(history.watchedDurationSeconds)} • $percent%';
    }
    return '$availability • Sudah dibuka';
  }

  List<EpisodeItem> get _filteredEpisodes {
    final detail = _detail;
    if (detail == null) return const [];
    final episodes = detail.episodeList.where((episode) {
      final history = _historyFor(episode.episodeId);
      final matchesSearch =
          _episodeSearchQuery.isEmpty ||
          episode.title.toLowerCase().contains(_episodeSearchQuery) ||
          (episode.eps != null &&
              episode.eps.toString() == _episodeSearchQuery);
      final matchesFilter = switch (_episodeFilter) {
        'completed' => history?.isCompleted == true,
        'watching' => history != null && !history.isCompleted,
        'unwatched' => history == null,
        _ => true,
      };
      return matchesSearch && matchesFilter;
    }).toList();
    episodes.sort((a, b) {
      final first = a.eps ?? detail.episodeList.indexOf(a);
      final second = b.eps ?? detail.episodeList.indexOf(b);
      return _episodeDescending
          ? second.compareTo(first)
          : first.compareTo(second);
    });
    return episodes;
  }

  Future<void> _setEpisodeWatched(EpisodeItem episode, bool watched) async {
    final detail = _detail;
    if (detail == null) return;
    await _storage.markEpisodeWatched(
      animeId: widget.item.animeId,
      episodeId: episode.episodeId,
      animeTitle: detail.title,
      episodeTitle: episode.title,
      poster: detail.poster,
      provider: widget.item.provider,
      watched: watched,
    );
    if (mounted) setState(() {});
  }

  Future<void> _setEpisodesWatched(
    List<EpisodeItem> episodes,
    bool watched,
  ) async {
    final detail = _detail;
    if (detail == null || episodes.isEmpty) return;
    final episodeIds = episodes.map((episode) => episode.episodeId).toSet();
    final previous = _storage
        .getHistory()
        .where(
          (item) =>
              item.provider == widget.item.provider &&
              item.animeId == widget.item.animeId &&
              episodeIds.contains(item.episodeId),
        )
        .toList();
    await _storage.markEpisodesWatchedBulk(
      animeId: widget.item.animeId,
      animeTitle: detail.title,
      poster: detail.poster,
      provider: widget.item.provider,
      episodes: episodes,
      watched: watched,
    );
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          watched
              ? '${episodes.length} episode ditandai selesai.'
              : 'Progress ${episodes.length} episode direset.',
        ),
        action: SnackBarAction(
          label: 'Urungkan',
          onPressed: () async {
            await _storage.restoreSeriesHistory(
              widget.item.provider,
              widget.item.animeId,
              previous,
              episodeIds: episodeIds,
            );
            if (mounted) setState(() {});
          },
        ),
      ),
    );
  }

  Future<void> _confirmBulkWatchAction(bool watched) async {
    final episodes = _detail?.episodeList ?? const <EpisodeItem>[];
    if (episodes.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(watched ? 'Tandai semua selesai?' : 'Reset progress seri?'),
        content: Text(
          watched
              ? 'Semua ${episodes.length} episode akan ditandai sudah ditonton.'
              : 'Riwayat tontonan seluruh episode seri ini akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(watched ? 'Tandai Semua' : 'Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _setEpisodesWatched(episodes, watched);
  }

  Future<void> _toggleEpisodeQueue(EpisodeItem episode) async {
    final detail = _detail;
    if (detail == null) return;
    await _storage.togglePlaybackQueue(
      AnimeItem(
        title: detail.title,
        poster: detail.poster,
        animeId: widget.item.animeId,
        directEpisodeId: episode.episodeId,
        provider: widget.item.provider,
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _storage.saveLastContentRoute({
      'type': 'detail',
      'animeId': widget.item.animeId,
      'title': widget.item.title,
      'poster': widget.item.poster,
      'provider': widget.item.provider,
    });
    if (widget.autoPlayFirstEpisode && _explicitEpisodeId != null) return;
    _fetchDetail();
  }

  Future<void> _fetchJikanInfo([String? customQuery]) async {
    final query = customQuery ?? _detail?.title ?? widget.item.title;
    if (query.trim().isEmpty) return;
    setState(() => _isLoadingJikan = true);
    try {
      final info = await _apiService.findJikanInfoByTitle(query);
      if (mounted) {
        setState(() {
          _jikanInfo = info;
          _isLoadingJikan = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingJikan = false);
      }
    }
  }

  String? get _explicitEpisodeId {
    if (AnimeProviders.byId(widget.item.provider).downloadOnly) return null;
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
          if (!AnimeProviders.byId(widget.item.provider).downloadOnly &&
              widget.autoPlayFirstEpisode &&
              data.episodeList.isNotEmpty) {
            _fallbackEpisodeId = _suggestedEpisode?.episodeId;
          }
          _isLoading = false;
        });
        await _storage.markEpisodesSeen(
          widget.item.provider,
          widget.item.animeId,
        );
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
    if (AnimeProviders.byId(widget.item.provider).downloadOnly &&
        _detail != null &&
        !_isLoading &&
        _errorMessage == null) {
      return BatchDetailView(item: widget.item, detail: _detail!);
    }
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
          PopupMenuButton<String>(
            tooltip: 'Kelola status episode',
            onSelected: (action) {
              if (action == 'all_watched') {
                _confirmBulkWatchAction(true);
              } else if (action == 'reset_progress') {
                _confirmBulkWatchAction(false);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'all_watched',
                child: Text('Tandai semua selesai'),
              ),
              PopupMenuItem(
                value: 'reset_progress',
                child: Text('Reset progress seri'),
              ),
            ],
          ),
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
          IconButton(
            tooltip: 'Informasi Resmi (MyAnimeList)',
            icon: const Icon(Icons.info_outline_rounded),
            color: _jikanInfo != null
                ? AppTheme.brandCyan
                : AppTheme.ytTextPrimary,
            onPressed: () {
              if (_jikanInfo != null) {
                JikanInfoSheet.show(
                  context,
                  animeInfo: _jikanInfo!,
                  activeProvider: widget.item.provider,
                );
              } else {
                JikanSearchDialog.show(
                  context,
                  initialQuery: _detail?.title ?? widget.item.title,
                  onSelected: (selected) {
                    setState(() => _jikanInfo = selected);
                  },
                );
              }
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
                          onPressed: _suggestedEpisode == null
                              ? null
                              : _openSuggestedEpisode,
                          icon: const Icon(Icons.play_arrow_rounded, size: 24),
                          label: Text(
                            _suggestedEpisode == null
                                ? 'Episode belum tersedia'
                                : _historyFor(
                                            _suggestedEpisode!.episodeId,
                                          )?.watchedDurationSeconds !=
                                          null &&
                                      _historyFor(
                                            _suggestedEpisode!.episodeId,
                                          )!.watchedDurationSeconds >
                                          0 &&
                                      !_historyFor(
                                        _suggestedEpisode!.episodeId,
                                      )!.isCompleted
                                ? 'Lanjut menonton'
                                : 'Mulai menonton',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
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

                      if (_suggestedEpisode != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            _suggestedEpisode!.title,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.ytTextSecondary,
                            ),
                          ),
                        ),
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
                          _buildButtonAction(
                            icon: Icons.menu_book_rounded,
                            label: 'Info MAL',
                            isActive: _jikanInfo != null,
                            onTap: () async {
                              if (_jikanInfo != null) {
                                JikanInfoSheet.show(
                                  context,
                                  animeInfo: _jikanInfo!,
                                  activeProvider: widget.item.provider,
                                );
                              } else {
                                if (!_isLoadingJikan) {
                                  await _fetchJikanInfo();
                                  if (!context.mounted) return;
                                  if (_jikanInfo != null) {
                                    JikanInfoSheet.show(
                                      context,
                                      animeInfo: _jikanInfo!,
                                      activeProvider: widget.item.provider,
                                    );
                                    return;
                                  }
                                }
                                if (!context.mounted) return;
                                JikanSearchDialog.show(
                                  context,
                                  initialQuery:
                                      _detail?.title ?? widget.item.title,
                                  onSelected: (selected) {
                                    setState(() => _jikanInfo = selected);
                                  },
                                );
                              }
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
                          if (_detail?.duration?.isNotEmpty == true)
                            _buildBadge(
                              Icons.schedule_rounded,
                              _detail!.duration!,
                              AppTheme.brandCyan,
                            ),
                          if (_detail?.releaseDate?.isNotEmpty == true)
                            _buildBadge(
                              Icons.calendar_month_outlined,
                              _detail!.releaseDate!,
                              AppTheme.brandGold,
                            ),
                          _buildBadge(
                            Icons.cloud_done_outlined,
                            'Detail offline',
                            Colors.tealAccent,
                          ),
                          _buildBadge(
                            Icons.dns_outlined,
                            widget.item.provider.toUpperCase(),
                            AppTheme.brandPurple,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Jikan MyAnimeList Information Card (shown once loaded or searched)
                      if (_jikanInfo != null) ...[
                        JikanAnimeInfoCard(
                          animeInfo: _jikanInfo,
                          isLoading: _isLoadingJikan,
                          activeProvider: widget.item.provider,
                          onSearchAnother: () {
                            JikanSearchDialog.show(
                              context,
                              initialQuery: _detail?.title ?? widget.item.title,
                              onSelected: (selected) {
                                setState(() => _jikanInfo = selected);
                              },
                            );
                          },
                          onViewDetails: () => JikanInfoSheet.show(
                            context,
                            animeInfo: _jikanInfo!,
                            activeProvider: widget.item.provider,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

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
                        GenreLinks(
                          genres: _detail!.genres,
                          provider: widget.item.provider,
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

                      if (_detail != null &&
                          _detail!.episodeList.isNotEmpty) ...[
                        Builder(
                          builder: (context) {
                            final completed = _detail!.episodeList
                                .where(
                                  (episode) =>
                                      _historyFor(
                                        episode.episodeId,
                                      )?.isCompleted ==
                                      true,
                                )
                                .length;
                            final total = _detail!.episodeList.length;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.ytSurfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppTheme.ytBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.insights_rounded,
                                        size: 18,
                                        color: AppTheme.brandCyan,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          completed == total
                                              ? 'Seri selesai ditonton'
                                              : '$completed dari $total episode selesai',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.ytTextPrimary,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${((completed / total) * 100).round()}%',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.ytTextSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  LinearProgressIndicator(
                                    value: completed / total,
                                    minHeight: 4,
                                    borderRadius: BorderRadius.circular(2),
                                    backgroundColor: AppTheme.ytBackground,
                                    color: AppTheme.ytRed,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],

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

                      if (_detail != null && _detail!.episodeList.isNotEmpty)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            children: [
                              for (final filter in const [
                                ('all', 'Semua'),
                                ('unwatched', 'Belum'),
                                ('watching', 'Berjalan'),
                                ('completed', 'Selesai'),
                              ]) ...[
                                ChoiceChip(
                                  label: Text(filter.$2),
                                  selected: _episodeFilter == filter.$1,
                                  onSelected: (_) => setState(
                                    () => _episodeFilter = filter.$1,
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              FilterChip(
                                avatar: Icon(
                                  _episodeDescending
                                      ? Icons.arrow_downward_rounded
                                      : Icons.arrow_upward_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  _episodeDescending ? 'Terbaru' : 'Terlama',
                                ),
                                selected: _episodeDescending,
                                onSelected: (_) => setState(
                                  () =>
                                      _episodeDescending = !_episodeDescending,
                                ),
                              ),
                            ],
                          ),
                        ),

                      // Episodes List Items
                      if (_detail != null &&
                          _detail!.episodeList.isNotEmpty) ...[
                        ..._filteredEpisodes.map((ep) {
                          final history = _historyFor(ep.episodeId);
                          final isCompleted = history?.isCompleted == true;
                          final isInProgress =
                              history != null && !history.isCompleted;
                          final isQueued = _storage.isInPlaybackQueue(
                            ep.episodeId,
                            provider: widget.item.provider,
                          );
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
                                _episodeSubtitle(ep, history),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.ytTextSecondary,
                                ),
                              ),
                              trailing: PopupMenuButton<String>(
                                tooltip: 'Opsi episode',
                                icon: Icon(
                                  isCompleted
                                      ? Icons.check_circle_rounded
                                      : isInProgress
                                      ? Icons.schedule_rounded
                                      : isQueued
                                      ? Icons.queue_play_next_rounded
                                      : Icons.more_vert_rounded,
                                  color: isCompleted
                                      ? Colors.greenAccent
                                      : isInProgress
                                      ? Colors.orangeAccent
                                      : AppTheme.brandCyan,
                                ),
                                onSelected: (action) {
                                  if (action == 'watched') {
                                    _setEpisodeWatched(ep, !isCompleted);
                                  } else if (action == 'queue') {
                                    _toggleEpisodeQueue(ep);
                                  } else if (action == 'watched_until') {
                                    final episodeIndex = _detail!.episodeList
                                        .indexOf(ep);
                                    _setEpisodesWatched(
                                      _detail!.episodeList.sublist(
                                        0,
                                        episodeIndex + 1,
                                      ),
                                      true,
                                    );
                                  }
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem(
                                    value: 'watched',
                                    child: Text(
                                      isCompleted
                                          ? 'Tandai belum ditonton'
                                          : 'Tandai selesai',
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'watched_until',
                                    child: const Text(
                                      'Tandai sampai episode ini',
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'queue',
                                    child: Text(
                                      isQueued
                                          ? 'Hapus dari antrean'
                                          : 'Tambahkan ke antrean',
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () async {
                                await Navigator.push(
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
                                if (mounted) setState(() {});
                              },
                            ),
                          );
                        }),
                        if (_filteredEpisodes.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 28,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.ytSurface,
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: AppTheme.ytBorder,
                                width: 0.7,
                              ),
                            ),
                            child: const Column(
                              children: [
                                Icon(
                                  Icons.filter_alt_off_rounded,
                                  color: AppTheme.ytTextSecondary,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'Tidak ada episode yang cocok dengan filter.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppTheme.ytTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ] else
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
