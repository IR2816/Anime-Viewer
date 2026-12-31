import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/jikan_anime_info.dart';
import '../services/anime_api_service.dart';
import '../theme/app_theme.dart';
import '../utils/image_helper.dart';

/// Modal Bottom Sheet to present complete MyAnimeList (Jikan) information
class JikanInfoSheet extends StatefulWidget {
  final JikanAnimeInfo animeInfo;
  final String? activeProvider;
  final ValueChanged<String>? onWatchOnProvider;

  const JikanInfoSheet({
    super.key,
    required this.animeInfo,
    this.activeProvider,
    this.onWatchOnProvider,
  });

  static Future<void> show(
    BuildContext context, {
    required JikanAnimeInfo animeInfo,
    String? activeProvider,
    ValueChanged<String>? onWatchOnProvider,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => JikanInfoSheet(
        animeInfo: animeInfo,
        activeProvider: activeProvider,
        onWatchOnProvider: onWatchOnProvider,
      ),
    );
  }

  @override
  State<JikanInfoSheet> createState() => _JikanInfoSheetState();
}

class _JikanInfoSheetState extends State<JikanInfoSheet> {
  final _apiService = AnimeApiService();
  List<JikanCharacter> _characters = const [];
  bool _isLoadingCharacters = true;
  bool _charactersError = false;

  @override
  void initState() {
    super.initState();
    _fetchCharacters();
  }

  Future<void> _fetchCharacters() async {
    try {
      final chars = await _apiService.getJikanCharacters(
        widget.animeInfo.malId,
      );
      if (mounted) {
        setState(() {
          _characters = chars;
          _isLoadingCharacters = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingCharacters = false;
          _charactersError = true;
        });
      }
    }
  }

  Future<void> _openTrailer() async {
    final youtubeId = widget.animeInfo.trailerYoutubeId;
    final trailerUrl = widget.animeInfo.trailerUrl;
    final urlString = youtubeId != null && youtubeId.isNotEmpty
        ? 'https://www.youtube.com/watch?v=$youtubeId'
        : trailerUrl;

    if (urlString == null || urlString.isEmpty) return;
    final uri = Uri.tryParse(urlString);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openMalPage() async {
    final url = widget.animeInfo.url;
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.animeInfo;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: AppTheme.ytBackground,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: AppTheme.ytBorder, width: 1)),
          ),
          child: Column(
            children: [
              // Top drag indicator
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 42,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: AppTheme.ytTextTertiary.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),

              // Sheet title bar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E51A2).withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFF5B8DEF).withValues(alpha: 0.5),
                          width: 0.8,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 11,
                            color: Color(0xFF8AB4F8),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'MYANIMELIST',
                            style: TextStyle(
                              color: Color(0xFFDBEAFE),
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        info.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.ytTextPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                      color: AppTheme.ytTextSecondary,
                    ),
                  ],
                ),
              ),
              const Divider(color: AppTheme.ytBorder, height: 1),

              // Content body
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                  children: [
                    // Top Hero Card
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Poster
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: CachedNetworkImage(
                            imageUrl: ImageHelper.getProxiedUrl(
                              info.bestImageUrl,
                            ),
                            width: 100,
                            height: 146,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => Container(
                              width: 100,
                              height: 146,
                              color: AppTheme.ytSurfaceElevated,
                              child: const Icon(Icons.movie_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),

                        // Metadata details
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                info.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.ytTextPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                ),
                              ),
                              if (info.titleJapanese != null) ...[
                                const SizedBox(height: 3),
                                Text(
                                  info.titleJapanese!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.ytTextTertiary,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),

                              // Score & Ranking Row
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (info.score != null)
                                    _buildPill(
                                      icon: Icons.star_rounded,
                                      label: '${info.score}',
                                      color: AppTheme.brandGold,
                                    ),
                                  if (info.rank != null)
                                    _buildPill(
                                      icon: Icons.emoji_events_rounded,
                                      label: 'Rank #${info.rank}',
                                      color: AppTheme.brandCyan,
                                    ),
                                  if (info.popularity != null)
                                    _buildPill(
                                      icon: Icons.trending_up_rounded,
                                      label: 'Pop #${info.popularity}',
                                      color: AppTheme.brandPurple,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),

                              // Studio & Status Info
                              if (info.studios.isNotEmpty)
                                Text(
                                  'Studio: ${info.studios.join(', ')}',
                                  style: const TextStyle(
                                    color: AppTheme.ytTextSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              Text(
                                '${info.type ?? 'TV'} • ${info.episodes != null ? '${info.episodes} Ep' : 'Eps ?'} • ${info.status ?? 'Status n/a'}',
                                style: const TextStyle(
                                  color: AppTheme.ytTextTertiary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Watch / Provider Bridge Button (if requested)
                    if (widget.onWatchOnProvider != null) ...[
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onWatchOnProvider!(info.displayTitle);
                          },
                          icon: const Icon(Icons.play_circle_fill_rounded),
                          label: Text(
                            'Cari & Nonton di ${widget.activeProvider?.toUpperCase() ?? 'STREAMING'}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.ytRed,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Action buttons: Trailer & MAL Website
                    Row(
                      children: [
                        if (info.trailerYoutubeId != null ||
                            info.trailerUrl != null) ...[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openTrailer,
                              icon: const Icon(
                                Icons.smart_display_rounded,
                                color: Color(0xFFFF0000),
                                size: 18,
                              ),
                              label: const Text('Tonton Trailer'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.ytTextPrimary,
                                side: const BorderSide(
                                  color: AppTheme.ytBorder,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (info.url != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openMalPage,
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 16,
                                color: AppTheme.brandCyan,
                              ),
                              label: const Text('Buka di MAL'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.ytTextPrimary,
                                side: const BorderSide(
                                  color: AppTheme.ytBorder,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Genres & Themes Chips
                    if (info.genres.isNotEmpty || info.themes.isNotEmpty) ...[
                      const Text(
                        'Genre & Tema',
                        style: TextStyle(
                          color: AppTheme.ytTextPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final g in info.genres)
                            _buildTagChip(g, AppTheme.ytChipBackground),
                          for (final t in info.themes)
                            _buildTagChip(
                              t,
                              AppTheme.brandPurple.withValues(alpha: 0.15),
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),
                    ],

                    // Synopsis
                    const Text(
                      'Sinopsis Lengkap (MyAnimeList)',
                      style: TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      info.synopsis?.isNotEmpty == true
                          ? info.synopsis!
                          : 'Tidak ada sinopsis resmi dari MyAnimeList.',
                      style: const TextStyle(
                        color: AppTheme.ytTextSecondary,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),

                    if (info.background?.isNotEmpty == true) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'Latar Belakang / Trivia',
                        style: TextStyle(
                          color: AppTheme.brandGold,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        info.background!,
                        style: const TextStyle(
                          color: AppTheme.ytTextSecondary,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

                    // Characters & Voice Actors (Seiyuu) Section
                    const Text(
                      'Karakter & Pengisi Suara (Seiyuu)',
                      style: TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_isLoadingCharacters)
                      const SizedBox(
                        height: 110,
                        child: Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.brandCyan,
                          ),
                        ),
                      )
                    else if (_charactersError || _characters.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Data seiyuu & karakter tidak tersedia.',
                          style: TextStyle(
                            color: AppTheme.ytTextTertiary,
                            fontSize: 12,
                          ),
                        ),
                      )
                    else
                      SizedBox(
                        height: 135,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _characters.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (context, index) {
                            final c = _characters[index];
                            return Container(
                              width: 110,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppTheme.ytSurfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppTheme.ytBorder,
                                  width: 0.7,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      // Character image
                                      ClipOval(
                                        child: CachedNetworkImage(
                                          imageUrl: ImageHelper.getProxiedUrl(
                                            c.imageUrl,
                                          ),
                                          width: 38,
                                          height: 38,
                                          fit: BoxFit.cover,
                                          errorWidget: (_, _, _) => Container(
                                            width: 38,
                                            height: 38,
                                            color: AppTheme.ytSurface,
                                            child: const Icon(
                                              Icons.person,
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (c.voiceActorImageUrl != null) ...[
                                        const SizedBox(width: 6),
                                        ClipOval(
                                          child: CachedNetworkImage(
                                            imageUrl: ImageHelper.getProxiedUrl(
                                              c.voiceActorImageUrl!,
                                            ),
                                            width: 32,
                                            height: 32,
                                            fit: BoxFit.cover,
                                            errorWidget: (_, _, _) => Container(
                                              width: 32,
                                              height: 32,
                                              color: AppTheme.ytSurface,
                                              child: const Icon(
                                                Icons.mic,
                                                size: 14,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppTheme.ytTextPrimary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (c.voiceActorName != null)
                                    Text(
                                      c.voiceActorName!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: AppTheme.brandCyan,
                                        fontSize: 9,
                                      ),
                                    ),
                                  Text(
                                    c.role,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppTheme.ytTextTertiary,
                                      fontSize: 8,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 20),

                    // Theme songs (Opening & Ending)
                    if (info.openings.isNotEmpty ||
                        info.endings.isNotEmpty) ...[
                      const Text(
                        'Lagu Tema (Theme Songs)',
                        style: TextStyle(
                          color: AppTheme.ytTextPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (info.openings.isNotEmpty) ...[
                        const Text(
                          'Opening:',
                          style: TextStyle(
                            color: AppTheme.brandGold,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final op in info.openings)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.music_note_rounded,
                                  size: 14,
                                  color: AppTheme.brandGold,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    op,
                                    style: const TextStyle(
                                      color: AppTheme.ytTextSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 8),
                      ],
                      if (info.endings.isNotEmpty) ...[
                        const Text(
                          'Ending:',
                          style: TextStyle(
                            color: AppTheme.brandCyan,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final ed in info.endings)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.music_note_rounded,
                                  size: 14,
                                  color: AppTheme.brandCyan,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    ed,
                                    style: const TextStyle(
                                      color: AppTheme.ytTextSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPill({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagChip(String label, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.ytBorder, width: 0.6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppTheme.ytTextPrimary,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// Compact Jikan Information Card suitable for embedding in Detail or Watch screens
class JikanAnimeInfoCard extends StatelessWidget {
  final JikanAnimeInfo? animeInfo;
  final bool isLoading;
  final VoidCallback? onSearchAnother;
  final VoidCallback? onViewDetails;
  final String? activeProvider;
  final ValueChanged<String>? onWatchOnProvider;

  const JikanAnimeInfoCard({
    super.key,
    this.animeInfo,
    this.isLoading = false,
    this.onSearchAnother,
    this.onViewDetails,
    this.activeProvider,
    this.onWatchOnProvider,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.ytSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.ytBorder, width: 0.7),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppTheme.brandCyan,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Menghubungkan data resmi MyAnimeList...',
                style: TextStyle(color: AppTheme.ytTextSecondary, fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }

    if (animeInfo == null) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.ytSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.ytBorder, width: 0.7),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.info_outline_rounded,
              color: AppTheme.ytTextTertiary,
              size: 20,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Info resmi MAL belum terhubung otomatis.',
                style: TextStyle(color: AppTheme.ytTextTertiary, fontSize: 12),
              ),
            ),
            if (onSearchAnother != null)
              TextButton(
                onPressed: onSearchAnother,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.brandCyan,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Cari di MAL'),
              ),
          ],
        ),
      );
    }

    final info = animeInfo!;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.ytSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF5B8DEF).withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap:
              onViewDetails ??
              () => JikanInfoSheet.show(
                context,
                animeInfo: info,
                activeProvider: activeProvider,
                onWatchOnProvider: onWatchOnProvider,
              ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row with MAL pill and score
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E51A2).withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFF5B8DEF).withValues(alpha: 0.5),
                          width: 0.7,
                        ),
                      ),
                      child: const Text(
                        'MAL',
                        style: TextStyle(
                          color: Color(0xFFDBEAFE),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (info.score != null) ...[
                      const Icon(
                        Icons.star_rounded,
                        color: AppTheme.brandGold,
                        size: 16,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${info.score}',
                        style: const TextStyle(
                          color: AppTheme.brandGold,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                    if (info.rank != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '• Rank #${info.rank}',
                        style: const TextStyle(
                          color: AppTheme.brandCyan,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const Spacer(),
                    const Text(
                      'Lihat Detail MAL',
                      style: TextStyle(
                        color: AppTheme.brandCyan,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: AppTheme.brandCyan,
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Title & Studio/Season
                Text(
                  info.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (info.studios.isNotEmpty) info.studios.first,
                    if (info.year != null) '${info.year}',
                    if (info.type != null) info.type,
                    if (info.episodes != null) '${info.episodes} Ep',
                  ].join(' • '),
                  style: const TextStyle(
                    color: AppTheme.ytTextTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Search Dialog to search anime purely from MyAnimeList database
class JikanSearchDialog extends StatefulWidget {
  final String initialQuery;
  final ValueChanged<JikanAnimeInfo> onSelected;

  const JikanSearchDialog({
    super.key,
    required this.initialQuery,
    required this.onSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required String initialQuery,
    required ValueChanged<JikanAnimeInfo> onSelected,
  }) {
    return showDialog(
      context: context,
      builder: (_) =>
          JikanSearchDialog(initialQuery: initialQuery, onSelected: onSelected),
    );
  }

  @override
  State<JikanSearchDialog> createState() => _JikanSearchDialogState();
}

class _JikanSearchDialogState extends State<JikanSearchDialog> {
  final _apiService = AnimeApiService();
  late final TextEditingController _controller;
  bool _isLoading = false;
  String? _error;
  List<JikanAnimeInfo> _results = [];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.trim().isNotEmpty) {
      _performSearch(widget.initialQuery);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _performSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list = await _apiService.searchJikanAnime(clean, limit: 10);
      if (mounted) {
        setState(() {
          _results = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = AnimeApiService.readableError(e);
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTheme.ytBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppTheme.ytBorder, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520, maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E51A2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'MAL SEARCH',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Cari Informasi di MAL',
                      style: TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Search field
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppTheme.ytSurfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.ytBorder),
                ),
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _performSearch,
                  style: const TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Ketik judul anime...',
                    hintStyle: const TextStyle(
                      color: AppTheme.ytTextTertiary,
                      fontSize: 12,
                    ),
                    border: InputBorder.none,
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search, size: 18),
                      onPressed: () => _performSearch(_controller.text),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Results list
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.brandCyan,
                        ),
                      )
                    : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.cloud_off_rounded,
                                size: 32,
                                color: AppTheme.ytTextTertiary,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppTheme.ytTextSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: () =>
                                    _performSearch(_controller.text),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 16,
                                ),
                                label: const Text('Coba Lagi'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.ytRed,
                                  minimumSize: const Size(48, 40),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _results.isEmpty
                    ? const Center(
                        child: Text(
                          'Tidak ada anime ditemukan di database MAL.',
                          style: TextStyle(
                            color: AppTheme.ytTextTertiary,
                            fontSize: 12,
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _results.length,
                        separatorBuilder: (_, _) =>
                            const Divider(color: AppTheme.ytBorder, height: 1),
                        itemBuilder: (context, index) {
                          final item = _results[index];
                          return ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 4,
                            ),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: CachedNetworkImage(
                                imageUrl: ImageHelper.getProxiedUrl(
                                  item.imageUrl,
                                ),
                                width: 36,
                                height: 50,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => Container(
                                  width: 36,
                                  height: 50,
                                  color: AppTheme.ytSurface,
                                  child: const Icon(Icons.movie, size: 16),
                                ),
                              ),
                            ),
                            title: Text(
                              item.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.ytTextPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '★ ${item.score ?? '-'} • ${item.type ?? 'TV'} • ${item.year ?? '-'}',
                              style: const TextStyle(
                                color: AppTheme.brandGold,
                                fontSize: 11,
                              ),
                            ),
                            trailing: const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 18,
                              color: AppTheme.brandCyan,
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              widget.onSelected(item);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
