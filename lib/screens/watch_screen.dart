import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/anime_model.dart';
import '../theme/app_theme.dart';
import '../services/anime_api_service.dart';
import '../services/storage_service.dart';
import '../services/picture_in_picture_service.dart';
import '../services/subtitle_file_service.dart';
import '../widgets/video_player_embed.dart';
import '../widgets/anime_video_card.dart';
import 'anime_detail_screen.dart';
import 'downloads_screen.dart';
import 'in_app_browser_screen.dart';
import '../utils/image_helper.dart';

class WatchScreen extends StatefulWidget {
  final String episodeSlug;
  final String animeTitle;
  final String poster;
  final String? animeSlug;
  final String provider;
  final Duration? startPosition;

  const WatchScreen({
    super.key,
    required this.episodeSlug,
    required this.animeTitle,
    required this.poster,
    this.animeSlug,
    this.provider = 'otakudesu',
    this.startPosition,
  });

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> with WidgetsBindingObserver {
  final _apiService = AnimeApiService();
  final _storage = StorageService();
  final _pictureInPicture = PictureInPictureService();

  bool _isLoading = true;
  String? _errorMessage;
  EpisodeStreamData? _streamData;
  AnimeDetail? _animeDetail;

  String? _currentStreamUrl;
  String? _currentServerName;
  String? _currentQuality;
  bool _isDescriptionExpanded = false;
  Duration _lastPlaybackPosition = Duration.zero;
  Duration _lastPlaybackDuration = Duration.zero;
  DateTime? _lastProgressSavedAt;
  Future<void> _progressSaveChain = Future<void>.value();
  WatchHistoryItem? _initialHistory;
  final Set<String> _failedServers = {};
  bool _recoveringPlayer = false;
  bool _autoDeleteTriggered = false;
  Timer? _sleepTimer;
  DateTime? _sleepTimerEndsAt;
  bool _sleepAfterEpisode = false;
  int _pauseSignal = 0;
  List<LocalSubtitleCue> _localSubtitles = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _storage.saveLastContentRoute({
      'type': 'watch',
      'episodeId': widget.episodeSlug,
      'animeId': widget.animeSlug,
      'title': widget.animeTitle,
      'poster': widget.poster,
      'provider': widget.provider,
    });
    _pictureInPicture.registerPlayer();
    for (final item in _storage.getHistory()) {
      if (item.episodeId == widget.episodeSlug &&
          item.provider == widget.provider) {
        _initialHistory = item;
        if (item.isCompleted && item.totalDurationSeconds > 0) {
          _lastPlaybackPosition = Duration(seconds: item.totalDurationSeconds);
          _lastPlaybackDuration = Duration(seconds: item.totalDurationSeconds);
        } else if (!item.isCompleted) {
          _lastPlaybackPosition = Duration(
            seconds: item.watchedDurationSeconds,
          );
          _lastPlaybackDuration = Duration(seconds: item.totalDurationSeconds);
        }
        break;
      }
    }
    _loadEpisodeData(widget.episodeSlug);
  }

  Duration get _smartResumePosition {
    if (widget.startPosition != null) return widget.startPosition!;
    final history = _initialHistory;
    if (history == null || history.isCompleted) return Duration.zero;
    final watched = history.watchedDurationSeconds;
    final total = history.totalDurationSeconds;
    if (watched < 30) return Duration.zero;
    if (total > 0 && total - watched <= 120) return Duration.zero;
    return Duration(seconds: watched);
  }

  String get _sleepTimerLabel {
    if (_sleepAfterEpisode) return 'Akhir Episode';
    final endsAt = _sleepTimerEndsAt;
    if (endsAt == null) return 'Sleep Timer';
    final minutes = endsAt.difference(DateTime.now()).inMinutes + 1;
    return 'Tidur ${minutes.clamp(1, 99)}m';
  }

  Future<void> _showSleepTimerSheet() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              leading: Icon(Icons.bedtime_outlined),
              title: Text('Sleep timer'),
              subtitle: Text('Timer hanya berlaku pada layar tonton ini.'),
            ),
            for (final option in const [
              ('15', '15 menit'),
              ('30', '30 menit'),
              ('60', '60 menit'),
              ('episode', 'Setelah episode selesai'),
              ('off', 'Matikan timer'),
            ])
              ListTile(
                leading: Icon(
                  option.$1 == 'off'
                      ? Icons.timer_off_outlined
                      : Icons.timer_outlined,
                ),
                title: Text(option.$2),
                onTap: () => Navigator.pop(sheetContext, option.$1),
              ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerEndsAt = null;
    _sleepAfterEpisode = selected == 'episode';
    final minutes = int.tryParse(selected);
    if (minutes != null) {
      final duration = Duration(minutes: minutes);
      _sleepTimerEndsAt = DateTime.now().add(duration);
      _sleepTimer = Timer(duration, () {
        if (!mounted) return;
        setState(() {
          _pauseSignal++;
          _sleepTimerEndsAt = null;
          _sleepTimer = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sleep timer menjeda video.')),
        );
      });
    }
    setState(() {});
  }

  Future<void> _loadEpisodeData(String slug) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final stream = await _apiService.getEpisodeForProvider(
        slug,
        provider: widget.provider,
      );

      _streamData = stream;
      _currentStreamUrl = stream.defaultStreamingUrl ?? stream.streamUrl;

      final choices = _serverChoices(stream);
      if (choices.isNotEmpty) {
        final preferred = _storage.getPreferredServer(widget.provider);
        var preferredQuality = _storage.getPreferredQuality();
        if (_storage.getDataSaverEnabled() && preferredQuality == 'auto') {
          final ranked = [...choices]
            ..sort((a, b) => _qualityRank(a.$1).compareTo(_qualityRank(b.$1)));
          preferredQuality = ranked.first.$1;
        }
        bool qualityMatches(String title) =>
            preferredQuality == 'auto' ||
            title.toLowerCase().contains(preferredQuality.toLowerCase());
        final selected = choices.firstWhere(
          (choice) => choice.$2.title == preferred && qualityMatches(choice.$1),
          orElse: () => choices.firstWhere(
            (choice) => qualityMatches(choice.$1),
            orElse: () => choices.firstWhere(
              (choice) => choice.$2.title == preferred,
              orElse: () => choices.first,
            ),
          ),
        );
        _currentQuality = selected.$1;
        _currentServerName = selected.$2.title;
        if (selected.$2.directUrl?.isNotEmpty == true) {
          _currentStreamUrl = selected.$2.directUrl;
        } else if (selected.$2.serverId.isNotEmpty &&
            (preferred != null ||
                preferredQuality != 'auto' ||
                _currentStreamUrl == null)) {
          final resolved = await _apiService.getServerStreamUrl(
            selected.$2.serverId,
            provider: widget.provider,
          );
          if (resolved?.isNotEmpty == true) _currentStreamUrl = resolved;
        }
      }

      // Record locally without an additional API request. Progress is updated
      // by the native player while the episode is playing.
      if (_initialHistory == null) await _saveWatchProgress();

      // Load anime detail in background for synopsis & recommendations
      if (widget.animeSlug != null && widget.animeSlug!.isNotEmpty) {
        _loadAnimeDetail(widget.animeSlug!);
      }

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = AnimeApiService.readableError(e);
        });
      }
    }
  }

  int _qualityRank(String title) {
    final match = RegExp(r'(\d{3,4})').firstMatch(title);
    return int.tryParse(match?.group(1) ?? '') ?? 10000;
  }

  Future<void> _loadAnimeDetail(String slug) async {
    try {
      final detail = await _apiService.getDetailForProvider(
        slug,
        provider: widget.provider,
      );
      if (mounted) setState(() => _animeDetail = detail);
    } catch (_) {}
  }

  Future<void> _changeServer(StreamServer server) async {
    setState(() {
      _currentServerName = server.title;
    });

    if (server.directUrl != null && server.directUrl!.isNotEmpty) {
      setState(() => _currentStreamUrl = server.directUrl);
      await _storage.savePreferredServer(widget.provider, server.title);
      return;
    }

    if (server.serverId.isNotEmpty) {
      final url = await _apiService.getServerStreamUrl(
        server.serverId,
        provider: widget.provider,
      );
      if (url != null && mounted) {
        setState(() => _currentStreamUrl = url);
        await _storage.savePreferredServer(widget.provider, server.title);
      }
    }
  }

  List<(String, StreamServer)> _serverChoices([EpisodeStreamData? data]) => [
    for (final quality in (data ?? _streamData)?.qualities ?? <StreamQuality>[])
      for (final server in quality.serverList) (quality.title, server),
  ];

  String _serverKey(StreamServer server) =>
      '${server.title}::${server.serverId}::${server.directUrl ?? ''}';

  Future<void> _recoverPlayer(String message) async {
    if (_recoveringPlayer || !mounted) return;
    _recoveringPlayer = true;
    final currentName = _currentServerName;
    for (final choice in _serverChoices()) {
      if (choice.$2.title == currentName) {
        _failedServers.add(_serverKey(choice.$2));
      }
    }
    final candidates = _serverChoices()
        .where((choice) => !_failedServers.contains(_serverKey(choice.$2)))
        .toList();
    if (candidates.isEmpty) {
      _recoveringPlayer = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$message Tidak ada server cadangan lagi.')),
        );
      }
      return;
    }
    final next = candidates.first;
    _failedServers.add(_serverKey(next.$2));
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$message Mencoba ${next.$2.title}…')),
        );
        setState(() => _currentQuality = next.$1);
      }
      await _changeServer(next.$2);
    } catch (_) {
      _recoveringPlayer = false;
      await _recoverPlayer('Server ${next.$2.title} juga gagal.');
      return;
    }
    _recoveringPlayer = false;
  }

  EpisodeItem? get _nextEpisode {
    final episodes = _availableEpisodes;
    final currentIndex = episodes.indexWhere(
      (episode) => episode.episodeId == widget.episodeSlug,
    );
    if (currentIndex < 0) return null;
    final currentNumber = episodes[currentIndex].eps;
    if (currentNumber != null) {
      final newer =
          episodes
              .where((episode) => episode.eps != null)
              .where((episode) => episode.eps! > currentNumber)
              .toList()
            ..sort((a, b) => a.eps!.compareTo(b.eps!));
      if (newer.isNotEmpty) return newer.first;
    }
    return currentIndex + 1 < episodes.length
        ? episodes[currentIndex + 1]
        : null;
  }

  void _openEpisode(EpisodeItem episode) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => WatchScreen(
          episodeSlug: episode.episodeId,
          animeTitle: widget.animeTitle,
          poster: widget.poster,
          animeSlug: widget.animeSlug,
          provider: widget.provider,
        ),
      ),
    );
  }

  Future<void> _onPlaybackCompleted() async {
    await _saveWatchProgress(
      position: _lastPlaybackDuration,
      duration: _lastPlaybackDuration,
    );
    await _storage.removeFromPlaybackQueue(
      widget.episodeSlug,
      provider: widget.provider,
    );
    if (mounted) setState(() {});
    if (_sleepAfterEpisode) {
      _sleepAfterEpisode = false;
      if (mounted) {
        setState(() => _pauseSignal++);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sleep timer menghentikan autoplay berikutnya.'),
          ),
        );
      }
      return;
    }
    if (!mounted || !_storage.getAutoplayNext()) return;
    final next = _nextEpisode;
    if (next != null) {
      final shouldContinue = await _confirmNextPlayback(next.title);
      if (!mounted || !shouldContinue) return;
      _openEpisode(next);
      return;
    }
    final queue = _storage.getPlaybackQueue();
    if (queue.isNotEmpty) {
      final queued = queue.first;
      final shouldContinue = await _confirmNextPlayback(queued.title);
      if (!mounted || !shouldContinue) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => WatchScreen(
            episodeSlug: queued.directEpisodeId!,
            animeTitle: queued.title,
            poster: queued.poster,
            animeSlug: queued.animeId,
            provider: queued.provider,
          ),
        ),
      );
      return;
    }
  }

  Future<bool> _confirmNextPlayback(String title) async {
    final seconds = _storage.getNextEpisodeCountdown();
    if (seconds <= 0) return true;
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _NextEpisodeCountdownDialog(
            title: title,
            initialSeconds: seconds,
          ),
        ) ??
        false;
  }

  Future<void> _showSkipMarkerSheet() async {
    final markers = _storage.getPlaybackMarkers(widget.provider, _seriesId);
    final intro = markers['introEnd'];
    final recapStart = markers['recapStart'];
    final recapEnd = markers['recapEnd'];
    final outro = markers['outroStart'];
    final current = _lastPlaybackPosition.inSeconds;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              leading: Icon(Icons.content_cut_rounded),
              title: Text('Skip opening & ending lokal'),
              subtitle: Text(
                'Marker berlaku untuk seri ini dan tidak memakai API.',
              ),
            ),
            ListTile(
              enabled: current > 0,
              leading: const Icon(Icons.fast_forward_rounded),
              title: Text(
                intro == null
                    ? 'Set akhir opening di posisi sekarang'
                    : 'Opening dilewati sampai ${_formatMarker(intro)}',
              ),
              subtitle: Text('Posisi sekarang ${_formatMarker(current)}'),
              onTap: current <= 0
                  ? null
                  : () async {
                      await _storage.savePlaybackMarkers(
                        widget.provider,
                        _seriesId,
                        introEnd: current,
                        recapStart: recapStart,
                        recapEnd: recapEnd,
                        outroStart: outro,
                      );
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                      if (mounted) setState(() {});
                    },
            ),
            ListTile(
              enabled: current > 0,
              leading: const Icon(Icons.flag_outlined),
              title: Text(
                recapStart == null
                    ? 'Set awal recap di posisi sekarang'
                    : 'Awal recap ${_formatMarker(recapStart)}',
              ),
              onTap: current <= 0
                  ? null
                  : () async {
                      await _storage.savePlaybackMarkers(
                        widget.provider,
                        _seriesId,
                        introEnd: intro,
                        recapStart: current,
                        recapEnd: recapEnd,
                        outroStart: outro,
                      );
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                      if (mounted) setState(() {});
                    },
            ),
            ListTile(
              enabled:
                  current > 0 && recapStart != null && current > recapStart,
              leading: const Icon(Icons.fast_forward_outlined),
              title: Text(
                recapEnd == null
                    ? 'Set akhir recap di posisi sekarang'
                    : 'Akhir recap ${_formatMarker(recapEnd)}',
              ),
              subtitle: const Text(
                'Player native otomatis melompati rentang recap.',
              ),
              onTap: current <= 0 || recapStart == null || current <= recapStart
                  ? null
                  : () async {
                      await _storage.savePlaybackMarkers(
                        widget.provider,
                        _seriesId,
                        introEnd: intro,
                        recapStart: recapStart,
                        recapEnd: current,
                        outroStart: outro,
                      );
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                      if (mounted) setState(() {});
                    },
            ),
            ListTile(
              enabled: current > 0,
              leading: const Icon(Icons.skip_next_rounded),
              title: Text(
                outro == null
                    ? 'Set awal ending di posisi sekarang'
                    : 'Ending dimulai ${_formatMarker(outro)}',
              ),
              subtitle: const Text(
                'Saat marker tercapai, lanjut ke episode berikutnya.',
              ),
              onTap: current <= 0
                  ? null
                  : () async {
                      await _storage.savePlaybackMarkers(
                        widget.provider,
                        _seriesId,
                        introEnd: intro,
                        recapStart: recapStart,
                        recapEnd: recapEnd,
                        outroStart: current,
                      );
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                      if (mounted) setState(() {});
                    },
            ),
            if (intro != null ||
                recapStart != null ||
                recapEnd != null ||
                outro != null)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('Hapus semua marker seri'),
                onTap: () async {
                  await _storage.savePlaybackMarkers(
                    widget.provider,
                    _seriesId,
                  );
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                  if (mounted) setState(() {});
                },
              ),
          ],
        ),
      ),
    );
  }

  String _formatMarker(int seconds) {
    final duration = Duration(seconds: seconds);
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final remainder = duration.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    return '${duration.inHours > 0 ? '${duration.inHours}:' : ''}$minutes:$remainder';
  }

  Future<void> _addPlaybackBookmark() async {
    final position = _lastPlaybackPosition.inSeconds;
    if (position <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Putar video dahulu sebelum membuat bookmark.'),
        ),
      );
      return;
    }
    final controller = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Bookmark ${_formatMarker(position)}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(hintText: 'Catatan (opsional)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (note == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await _storage.savePlaybackBookmark(
      PlaybackBookmark(
        id: '${widget.provider}::${widget.episodeSlug}::$position::$now',
        provider: widget.provider,
        animeId: _seriesId,
        episodeId: widget.episodeSlug,
        animeTitle: widget.animeTitle,
        episodeTitle: _streamData?.title ?? widget.animeTitle,
        poster: widget.poster,
        positionSeconds: position,
        note: note,
        createdAt: now,
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bookmark waktu disimpan lokal.')),
      );
    }
  }

  Future<void> _importLocalSubtitle() async {
    final url = _currentStreamUrl;
    if (url == null || !ImageHelper.isDirectStreamUrl(url)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pilih server video langsung untuk memakai subtitle lokal.',
          ),
        ),
      );
      return;
    }
    final contents = await SubtitleFileService.pickText();
    if (!mounted || contents == null) return;
    final cues = SubtitleFileService.parse(
      contents,
      delayMs: _storage.getSubtitleDelayMs(),
    );
    if (cues.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('File subtitle tidak memiliki cue SRT/VTT yang valid.'),
        ),
      );
      return;
    }
    setState(() => _localSubtitles = cues);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${cues.length} baris subtitle lokal dimuat.')),
    );
  }

  void _onPlaybackProgress(Duration position, Duration duration) {
    _lastPlaybackPosition = position;
    _lastPlaybackDuration = duration;

    final now = DateTime.now();
    final isComplete = position >= duration;
    if (!isComplete &&
        _lastProgressSavedAt != null &&
        now.difference(_lastProgressSavedAt!) < const Duration(seconds: 5)) {
      return;
    }
    _lastProgressSavedAt = now;
    unawaited(_saveWatchProgress(position: position, duration: duration));
  }

  Future<void> _saveWatchProgress({
    Duration position = Duration.zero,
    Duration duration = Duration.zero,
  }) {
    final totalSeconds = duration.inSeconds;
    final previous = _initialHistory;
    final rawWatchedSeconds = totalSeconds > 0
        ? position.inSeconds.clamp(0, totalSeconds).toInt()
        : previous?.watchedDurationSeconds ?? 0;
    final rawProgress = totalSeconds > 0
        ? (rawWatchedSeconds / totalSeconds).clamp(0.0, 1.0).toDouble()
        : previous?.progress ?? 0.0;
    final closeToEnding =
        totalSeconds > 0 &&
        rawProgress >= 0.75 &&
        totalSeconds - rawWatchedSeconds <= 120;
    final progress = closeToEnding ? 1.0 : rawProgress;
    final watchedSeconds = closeToEnding ? totalSeconds : rawWatchedSeconds;
    final savedTotalSeconds = totalSeconds > 0
        ? totalSeconds
        : previous?.totalDurationSeconds ?? 0;

    final item = WatchHistoryItem(
      animeId: widget.animeSlug ?? _animeDetail?.animeId ?? widget.episodeSlug,
      episodeId: widget.episodeSlug,
      animeTitle: widget.animeTitle,
      episodeTitle: _streamData?.title ?? widget.animeTitle,
      poster: widget.poster,
      watchedTimestamp: DateTime.now().millisecondsSinceEpoch,
      progress: progress,
      watchedDurationSeconds: watchedSeconds,
      totalDurationSeconds: savedTotalSeconds,
      provider: widget.provider,
    );

    // Serialisasi write mencegah progress lama selesai ditulis setelah progress
    // yang lebih baru ketika lifecycle dan callback player terjadi berdekatan.
    final operation = _progressSaveChain.then((_) async {
      await _storage.saveHistory(item);
      if (progress >= 0.9 &&
          !_autoDeleteTriggered &&
          _storage.getAutoDeleteWatchedDownloads()) {
        _autoDeleteTriggered = true;
        unawaited(
          _apiService.deleteWatchedDownloads(
            provider: widget.provider,
            episodeId: widget.episodeSlug,
          ),
        );
      }
    });
    _progressSaveChain = operation.catchError((_) {});
    return _progressSaveChain;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(
        _saveWatchProgress(
          position: _lastPlaybackPosition,
          duration: _lastPlaybackDuration,
        ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sleepTimer?.cancel();
    unawaited(
      _saveWatchProgress(
        position: _lastPlaybackPosition,
        duration: _lastPlaybackDuration,
      ),
    );
    _pictureInPicture.unregisterPlayer();
    super.dispose();
  }

  Future<void> _copyToClipboard(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  String get _shareText =>
      'Tonton ${_streamData?.title ?? widget.animeTitle} di AnimeTube\n'
      'Anime: ${widget.animeTitle}\n'
      'Provider: ${widget.provider.toUpperCase()}\n'
      'Episode: ${widget.episodeSlug}';

  Future<String?> _resolveDownloadUrl(StreamServer server) async {
    String? downloadUrl = server.directUrl ?? server.href;
    if ((downloadUrl == null || downloadUrl.isEmpty) &&
        server.serverId.isNotEmpty) {
      downloadUrl = await _apiService.getServerStreamUrl(
        server.serverId,
        provider: widget.provider,
      );
    }
    return downloadUrl;
  }

  Future<void> _handleDownload(
    StreamServer server, {
    required bool openInBrowser,
  }) async {
    Navigator.pop(context);
    final downloadUrl = await _resolveDownloadUrl(server);

    if (downloadUrl == null || downloadUrl.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tautan unduhan belum tersedia di server ini.'),
          ),
        );
      }
      return;
    }

    if (!openInBrowser) {
      await _copyToClipboard(
        downloadUrl,
        'Tautan ${server.title} disalin untuk ADM atau downloader lain.',
      );
      return;
    }

    final uri = Uri.tryParse(downloadUrl);
    final opened =
        uri != null &&
        uri.hasScheme &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      await _copyToClipboard(
        downloadUrl,
        'Browser tidak dapat dibuka. Tautan download sudah disalin.',
      );
    }
  }

  Future<void> _enqueueInAppDownload(
    String quality,
    StreamServer server,
  ) async {
    final title = _streamData?.title ?? widget.animeTitle;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppTheme.ytSurfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.downloading, color: AppTheme.ytRed),
            SizedBox(width: 10),
            Text(
              'Konfirmasi Download AnimeTube',
              style: TextStyle(
                color: AppTheme.ytTextPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.ytTextPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.ytBackground,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.ytBorder, width: 0.5),
              ),
              child: Column(
                children: [
                  _buildAdmInfoRow(
                    'Kualitas & Server',
                    '$quality • ${server.title}',
                  ),
                  const SizedBox(height: 6),
                  _buildAdmInfoRow(
                    'Sumber Provider',
                    widget.provider.toUpperCase(),
                  ),
                  const SizedBox(height: 6),
                  _buildAdmInfoRow('Lokasi Simpan', 'Download/AnimeTube'),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Batal'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.ytRed),
            onPressed: () => Navigator.pop(dialogCtx, true),
            icon: const Icon(Icons.download, size: 18),
            label: const Text('Mulai Download'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    // Close download sheet if open
    Navigator.pop(context);

    var loadingOpen = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        backgroundColor: AppTheme.ytSurfaceElevated,
        content: Row(
          children: [
            CircularProgressIndicator(color: AppTheme.ytRed),
            SizedBox(width: 16),
            Expanded(
              child: Text(
                'Menyiapkan tautan dan antrean AnimeTube…',
                style: TextStyle(color: AppTheme.ytTextPrimary),
              ),
            ),
          ],
        ),
      ),
    );

    try {
      final downloadUrl = await _resolveDownloadUrl(server);
      if (!mounted) return;
      Navigator.pop(context);
      loadingOpen = false;

      if (downloadUrl == null || downloadUrl.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tautan download tidak tersedia.')),
        );
        return;
      }

      final enqueued = await _apiService.enqueueMediaDownload(
        url: downloadUrl,
        title: title,
        quality: quality,
        provider: widget.provider,
        episodeId: widget.episodeSlug,
      );

      if (!mounted) return;

      if (enqueued) {
        showDialog(
          context: context,
          builder: (successCtx) => AlertDialog(
            backgroundColor: AppTheme.ytSurfaceElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.greenAccent, size: 24),
                SizedBox(width: 10),
                Text(
                  'Unduhan Dimulai!',
                  style: TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            content: Text(
              '$title ($quality) telah masuk ke antrean Download Manager.',
              style: const TextStyle(
                color: AppTheme.ytTextSecondary,
                fontSize: 13,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(successCtx),
                child: const Text('Tutup'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.ytRed),
                onPressed: () {
                  Navigator.pop(successCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const DownloadsScreen()),
                  );
                },
                icon: const Icon(Icons.downloading, size: 18),
                label: const Text('Buka Download Manager'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Download belum dapat dimulai.')),
        );
      }
    } catch (error) {
      if (mounted) {
        if (loadingOpen) Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AnimeApiService.readableError(error))),
        );
      }
    }
  }

  Widget _buildAdmInfoRow(String label, String value) {
    return Row(
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: const TextStyle(
              color: AppTheme.ytTextTertiary,
              fontSize: 11,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppTheme.ytTextPrimary,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openDownloadInAppBrowser(
    StreamServer server, {
    String quality = 'Video',
  }) async {
    Navigator.pop(context);
    final url = await _resolveDownloadUrl(server);
    if (!mounted || url == null || url.isEmpty) return;
    final animeTitle = _streamData?.title ?? widget.animeTitle;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InAppBrowserScreen(
          url: url,
          title: animeTitle,
          quality: quality,
          provider: widget.provider,
          episodeId: widget.episodeSlug,
        ),
      ),
    );
  }

  void _showDownloadDialog() {
    final downloadQualities = _streamData?.downloadQualities.isNotEmpty == true
        ? _streamData!.downloadQualities
        : _streamData?.qualities ?? <StreamQuality>[];
    final options = <(String, StreamServer)>[
      for (final quality in downloadQualities)
        for (final server in quality.serverList) (quality.title, server),
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.ytSurfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.68,
          minChildSize: 0.38,
          maxChildSize: 0.92,
          expand: false,
          builder: (sheetContext, scrollController) => SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Pilih Server Download',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Download Manager',
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DownloadsScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.downloading_outlined),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Ketuk server untuk membuka browser in-app dan melewati halaman file host. Tautan file dapat dikirim ke AnimeTube atau disalin untuk ADM.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.ytTextSecondary,
                      height: 1.35,
                    ),
                  ),
                ),
                const Divider(height: 20),
                Expanded(
                  child: options.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Tidak ada tautan download dari API untuk episode ini.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppTheme.ytTextSecondary),
                            ),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                          itemCount: options.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (context, index) {
                            final (quality, server) = options[index];
                            return ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: AppTheme.ytChipBackground,
                                child: Icon(
                                  Icons.open_in_browser,
                                  color: AppTheme.ytRed,
                                ),
                              ),
                              title: Text(
                                '$quality • ${server.title}',
                                style: const TextStyle(
                                  color: AppTheme.ytTextPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: const Text(
                                'Browser in-app • tangkap tautan download',
                                style: TextStyle(
                                  color: AppTheme.ytTextTertiary,
                                  fontSize: 11,
                                ),
                              ),
                              trailing: PopupMenuButton<String>(
                                tooltip: 'Opsi lainnya',
                                onSelected: (action) {
                                  if (action == 'in_app') {
                                    _openDownloadInAppBrowser(
                                      server,
                                      quality: quality,
                                    );
                                  } else if (action == 'direct') {
                                    _enqueueInAppDownload(quality, server);
                                  } else {
                                    _handleDownload(
                                      server,
                                      openInBrowser: action == 'browser',
                                    );
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'in_app',
                                    child: Text('Browser in-app + Ad Shield'),
                                  ),
                                  PopupMenuItem(
                                    value: 'direct',
                                    child: Text(
                                      'Download Langsung (Direct MP4)',
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'browser',
                                    child: Text('Buka di browser eksternal'),
                                  ),
                                  PopupMenuItem(
                                    value: 'copy',
                                    child: Text('Salin link'),
                                  ),
                                ],
                              ),
                              onTap: () => _openDownloadInAppBrowser(
                                server,
                                quality: quality,
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String get _seriesSummary {
    if (widget.animeSlug == null && _animeDetail == null) {
      return 'Video standalone • ${widget.provider.toUpperCase()}';
    }
    final total = _animeDetail?.totalEpisodes?.trim();
    if (total != null && total.isNotEmpty && total != '0') {
      return '$total Episode • ${widget.provider.toUpperCase()}';
    }
    final available = _availableEpisodes.length;
    if (available > 0) {
      return '$available Episode tersedia • ${widget.provider.toUpperCase()}';
    }
    return 'Seri anime • ${widget.provider.toUpperCase()}';
  }

  List<EpisodeItem> get _availableEpisodes {
    final streamEpisodes = _streamData?.episodeList ?? const <EpisodeItem>[];
    final detailEpisodes = _animeDetail?.episodeList ?? const <EpisodeItem>[];
    return detailEpisodes.length > streamEpisodes.length
        ? detailEpisodes
        : streamEpisodes;
  }

  EpisodeItem? get _currentEpisode {
    for (final episode in _availableEpisodes) {
      if (episode.episodeId == widget.episodeSlug) return episode;
    }
    return null;
  }

  String get _seriesId =>
      widget.animeSlug ?? _animeDetail?.animeId ?? widget.episodeSlug;

  Widget _buildMetaBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.42), width: 0.7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusIconBadge(IconData icon, Color color, String tooltip) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        label: tooltip,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(
              color: color.withValues(alpha: 0.42),
              width: 0.7,
            ),
          ),
          child: Icon(icon, size: 14, color: color),
        ),
      ),
    );
  }

  Widget _buildInlineInfo(IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: AppTheme.ytTextSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLiked = _storage.isLiked(
      widget.episodeSlug,
      provider: widget.provider,
    );
    final isSubscribed = widget.animeSlug != null
        ? _storage.isSubscribed(widget.animeSlug!, provider: widget.provider)
        : false;
    final isInWatchLater = _storage.isInWatchLater(
      _seriesId,
      provider: widget.provider,
    );
    final currentHistory = _storage.getHistory().where(
      (item) =>
          item.provider == widget.provider &&
          item.episodeId == widget.episodeSlug,
    );
    final isCompleted =
        currentHistory.isNotEmpty && currentHistory.first.isCompleted;
    final isInProgress = currentHistory.isNotEmpty && !isCompleted;
    final playbackMarkers = _storage.getPlaybackMarkers(
      widget.provider,
      _seriesId,
    );

    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      body: SafeArea(
        child: Column(
          children: [
            // Top 16:9 Video Player Area
            VideoPlayerEmbed(
              streamUrl: _currentStreamUrl,
              poster: widget.poster,
              mediaTitle: _streamData?.title ?? widget.animeTitle,
              qualities: _streamData?.qualities ?? [],
              currentServerName: _currentServerName,
              currentQualityName: _currentQuality,
              onServerSelected: _changeServer,
              onPlaybackProgress: _onPlaybackProgress,
              onPlaybackCompleted: _onPlaybackCompleted,
              onPlaybackError: _recoverPlayer,
              initialPosition: _smartResumePosition,
              pauseSignal: _pauseSignal,
              subtitles: _localSubtitles,
              introEnd: playbackMarkers['introEnd'] == null
                  ? null
                  : Duration(seconds: playbackMarkers['introEnd']!),
              recapStart: playbackMarkers['recapStart'] == null
                  ? null
                  : Duration(seconds: playbackMarkers['recapStart']!),
              recapEnd: playbackMarkers['recapEnd'] == null
                  ? null
                  : Duration(seconds: playbackMarkers['recapEnd']!),
              outroStart: playbackMarkers['outroStart'] == null
                  ? null
                  : Duration(seconds: playbackMarkers['outroStart']!),
            ),

            // Scrollable Content under Player
            Expanded(
              child: _isLoading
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
                              onPressed: () =>
                                  _loadEpisodeData(widget.episodeSlug),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildMetaBadge(
                              Icons.play_circle_outline,
                              widget.provider.toUpperCase(),
                              AppTheme.ytRed,
                            ),
                            if (widget.animeSlug == null)
                              _buildMetaBadge(
                                Icons.movie_filter_outlined,
                                'STANDALONE',
                                Colors.purpleAccent,
                              ),
                            if (_currentEpisode?.eps != null)
                              _buildMetaBadge(
                                Icons.numbers_rounded,
                                'EP ${_currentEpisode!.eps}',
                                AppTheme.brandGold,
                              ),
                            if (_animeDetail?.type?.isNotEmpty == true)
                              _buildMetaBadge(
                                Icons.category_outlined,
                                _animeDetail!.type!,
                                AppTheme.brandPurple,
                              ),
                            if (_currentQuality != null)
                              _buildMetaBadge(
                                Icons.high_quality,
                                _currentQuality!,
                                Colors.blueAccent,
                              ),
                            if (_currentServerName != null)
                              _buildMetaBadge(
                                Icons.dns_outlined,
                                _currentServerName!,
                                Colors.greenAccent,
                              ),
                            if (isCompleted)
                              _buildMetaBadge(
                                Icons.check_circle_rounded,
                                'SUDAH DITONTON',
                                Colors.greenAccent,
                              )
                            else if (isInProgress)
                              _buildStatusIconBadge(
                                Icons.schedule_rounded,
                                Colors.orangeAccent,
                                'Belum selesai ditonton',
                              ),
                            if (isInWatchLater)
                              _buildMetaBadge(
                                Icons.bookmark_rounded,
                                'TERSIMPAN',
                                AppTheme.brandGold,
                              ),
                            if (isLiked)
                              _buildMetaBadge(
                                Icons.thumb_up_rounded,
                                'DISUKAI',
                                AppTheme.brandPurple,
                              ),
                            for (final genre in {
                              ...?_animeDetail?.genres,
                              ...?_streamData?.genres,
                            }.take(3))
                              _buildMetaBadge(
                                Icons.tag_rounded,
                                genre,
                                AppTheme.brandCyan,
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Episode Title
                        Text(
                          _streamData?.title ?? widget.animeTitle,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.ytTextPrimary,
                            height: 1.25,
                            letterSpacing: -0.35,
                          ),
                        ),
                        const SizedBox(height: 6),

                        // Views & Date Meta
                        Text(
                          '${widget.provider.toUpperCase()} • ${widget.animeTitle}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.ytTextSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // YouTube Action Buttons (Horizontal Scrolling Pills)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              // Like / Dislike Pill
                              Container(
                                decoration: BoxDecoration(
                                  color: isLiked
                                      ? AppTheme.ytRed.withValues(alpha: 0.16)
                                      : AppTheme.ytChipBackground,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: isLiked
                                        ? AppTheme.ytRed
                                        : Colors.transparent,
                                    width: 0.7,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    InkWell(
                                      borderRadius:
                                          const BorderRadius.horizontal(
                                            left: Radius.circular(18),
                                          ),
                                      onTap: () async {
                                        final isNowLiked = await _storage
                                            .toggleLike(
                                              widget.episodeSlug,
                                              provider: widget.provider,
                                              item: AnimeItem(
                                                title:
                                                    _streamData?.title ??
                                                    widget.animeTitle,
                                                poster: widget.poster,
                                                animeId: _seriesId,
                                                directEpisodeId:
                                                    widget.episodeSlug,
                                                provider: widget.provider,
                                              ),
                                            );
                                        if (!context.mounted) return;
                                        setState(() {});
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              isNowLiked
                                                  ? 'Episode ditambahkan ke daftar disukai'
                                                  : 'Episode dihapus dari daftar disukai',
                                            ),
                                          ),
                                        );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              isLiked
                                                  ? Icons.thumb_up
                                                  : Icons.thumb_up_outlined,
                                              size: 16,
                                              color: isLiked
                                                  ? AppTheme.ytRed
                                                  : AppTheme.ytTextPrimary,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              isLiked ? 'Disukai' : 'Suka',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: isLiked
                                                    ? AppTheme.ytRed
                                                    : AppTheme.ytTextPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Share Pill
                              _buildActionPill(
                                icon: Icons.share_outlined,
                                label: 'Bagikan',
                                onTap: () => _copyToClipboard(
                                  _shareText,
                                  'Info episode disalin ke clipboard',
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Download Pill
                              _buildActionPill(
                                icon: Icons.download_outlined,
                                label: 'Unduh',
                                onTap: _showDownloadDialog,
                              ),
                              const SizedBox(width: 8),

                              _buildActionPill(
                                icon: Icons.bookmark_add_outlined,
                                label: 'Tandai Waktu',
                                onTap: _addPlaybackBookmark,
                              ),
                              const SizedBox(width: 8),

                              _buildActionPill(
                                icon: _localSubtitles.isEmpty
                                    ? Icons.subtitles_outlined
                                    : Icons.subtitles_rounded,
                                label: _localSubtitles.isEmpty
                                    ? 'Subtitle'
                                    : 'Subtitle Aktif',
                                isActive: _localSubtitles.isNotEmpty,
                                onTap: _importLocalSubtitle,
                              ),
                              const SizedBox(width: 8),

                              _buildActionPill(
                                icon: Icons.picture_in_picture_alt_rounded,
                                label: 'Mini Player',
                                isActive: _storage.getPictureInPictureEnabled(),
                                onTap: () async {
                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );
                                  if (!_storage.getPictureInPictureEnabled()) {
                                    messenger.showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Aktifkan Picture-in-Picture dari tab Anda.',
                                        ),
                                      ),
                                    );
                                    return;
                                  }
                                  final entered = await _pictureInPicture
                                      .enterNow();
                                  if (!entered && context.mounted) {
                                    messenger.showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Perangkat belum mengizinkan mode Picture-in-Picture.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                              const SizedBox(width: 8),

                              _buildActionPill(
                                icon: Icons.content_cut_rounded,
                                label: 'Skip OP/Recap/ED',
                                isActive: playbackMarkers.isNotEmpty,
                                onTap: _showSkipMarkerSheet,
                              ),
                              const SizedBox(width: 8),

                              _buildActionPill(
                                icon: _sleepTimer != null || _sleepAfterEpisode
                                    ? Icons.bedtime_rounded
                                    : Icons.bedtime_outlined,
                                label: _sleepTimerLabel,
                                isActive:
                                    _sleepTimer != null || _sleepAfterEpisode,
                                onTap: _showSleepTimerSheet,
                              ),
                              const SizedBox(width: 8),

                              // Watchlist Pill
                              _buildActionPill(
                                icon: isInWatchLater
                                    ? Icons.playlist_add_check
                                    : Icons.playlist_add,
                                label: isInWatchLater ? 'Tersimpan' : 'Simpan',
                                isActive: isInWatchLater,
                                onTap: () async {
                                  final item = AnimeItem(
                                    title:
                                        _animeDetail?.title ??
                                        widget.animeTitle,
                                    poster: widget.poster,
                                    animeId: _seriesId,
                                    provider: widget.provider,
                                  );
                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );
                                  final isNowSaved = await _storage
                                      .toggleWatchLater(item);
                                  if (!context.mounted) return;
                                  setState(() {});
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        isNowSaved
                                            ? 'Ditambahkan ke Tonton Nanti'
                                            : 'Dihapus dari Tonton Nanti',
                                      ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(width: 8),

                              _buildActionPill(
                                icon:
                                    _storage.isInPlaybackQueue(
                                      widget.episodeSlug,
                                      provider: widget.provider,
                                    )
                                    ? Icons.playlist_add_check_rounded
                                    : Icons.queue_play_next_rounded,
                                label:
                                    _storage.isInPlaybackQueue(
                                      widget.episodeSlug,
                                      provider: widget.provider,
                                    )
                                    ? 'Di Antrean'
                                    : 'Antrekan',
                                isActive: _storage.isInPlaybackQueue(
                                  widget.episodeSlug,
                                  provider: widget.provider,
                                ),
                                onTap: () async {
                                  final added = await _storage
                                      .togglePlaybackQueue(
                                        AnimeItem(
                                          title:
                                              _animeDetail?.title ??
                                              widget.animeTitle,
                                          poster: widget.poster,
                                          animeId: _seriesId,
                                          directEpisodeId: widget.episodeSlug,
                                          provider: widget.provider,
                                        ),
                                      );
                                  if (!context.mounted) return;
                                  setState(() {});
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        added
                                            ? 'Episode ditambahkan ke antrean Putar Berikutnya'
                                            : 'Episode dihapus dari antrean',
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Anime Channel Card (Subscribe / Ikuti)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.ytSurfaceElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppTheme.ytBorder,
                              width: 0.6,
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: AppTheme.ytSurfaceElevated,
                                backgroundImage: widget.poster.isNotEmpty
                                    ? CachedNetworkImageProvider(
                                        ImageHelper.getProxiedUrl(
                                          widget.poster,
                                        ),
                                      )
                                    : null,
                                child: widget.poster.isEmpty
                                    ? const Icon(
                                        Icons.movie,
                                        color: AppTheme.ytRed,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    if (widget.animeSlug != null) {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              AnimeDetailScreen(
                                                item: AnimeItem(
                                                  title: widget.animeTitle,
                                                  poster: widget.poster,
                                                  animeId: widget.animeSlug!,
                                                  provider: widget.provider,
                                                ),
                                              ),
                                        ),
                                      );
                                    }
                                  },
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _animeDetail?.title ??
                                            widget.animeTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: AppTheme.ytTextPrimary,
                                        ),
                                      ),
                                      Text(
                                        _seriesSummary,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.ytTextSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              // Subscribe Button (Ikuti)
                              if (widget.animeSlug != null)
                                ElevatedButton(
                                  onPressed: () async {
                                    if (widget.animeSlug != null) {
                                      final item = AnimeItem(
                                        title: widget.animeTitle,
                                        poster: widget.poster,
                                        animeId: widget.animeSlug!,
                                        provider: widget.provider,
                                      );
                                      await _storage.toggleSubscription(item);
                                      setState(() {});
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isSubscribed
                                        ? AppTheme.ytChipBackground
                                        : AppTheme.ytRed,
                                    foregroundColor: isSubscribed
                                        ? AppTheme.ytTextPrimary
                                        : Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 0,
                                    ),
                                    minimumSize: const Size(0, 36),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  child: Text(
                                    isSubscribed ? 'Mengikuti' : 'Ikuti',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Expandable Description Box
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            setState(
                              () => _isDescriptionExpanded =
                                  !_isDescriptionExpanded,
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.ytSurfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppTheme.ytBorder,
                                width: 0.6,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      'Tentang Episode',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                        color: AppTheme.ytTextPrimary,
                                      ),
                                    ),
                                    const Spacer(),
                                    Icon(
                                      _isDescriptionExpanded
                                          ? Icons.keyboard_arrow_up
                                          : Icons.keyboard_arrow_down,
                                      color: AppTheme.ytTextSecondary,
                                      size: 18,
                                    ),
                                  ],
                                ),
                                if (_animeDetail?.score != null ||
                                    _animeDetail?.status != null) ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 6,
                                    children: [
                                      if (_animeDetail?.score != null)
                                        _buildInlineInfo(
                                          Icons.star_rounded,
                                          'Skor ${_animeDetail!.score}',
                                          Colors.amber,
                                        ),
                                      if (_animeDetail?.status != null)
                                        _buildInlineInfo(
                                          Icons.info_outline,
                                          _animeDetail!.status!,
                                          Colors.greenAccent,
                                        ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Text(
                                  _animeDetail?.synopsis.isNotEmpty == true
                                      ? _animeDetail!.synopsis
                                      : 'Nonton streaming anime ${_streamData?.title ?? widget.animeTitle} subtitle Indonesia kualitas HD.',
                                  maxLines: _isDescriptionExpanded ? 50 : 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.ytTextSecondary,
                                    height: 1.4,
                                  ),
                                ),
                                if (_animeDetail != null &&
                                    _animeDetail!.genres.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: _animeDetail!.genres.map((g) {
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.ytChipBackground,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          g,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppTheme.ytTextPrimary,
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Episode Selector Shelf (Horizontal pills)
                        if (_availableEpisodes.isNotEmpty) ...[
                          Row(
                            children: [
                              const Text(
                                'Episode lainnya',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.ytTextPrimary,
                                ),
                              ),
                              const Spacer(),
                              if (_nextEpisode != null)
                                TextButton.icon(
                                  onPressed: () => _openEpisode(_nextEpisode!),
                                  icon: const Icon(Icons.skip_next, size: 18),
                                  label: const Text('Berikutnya'),
                                ),
                              Text(
                                '${_availableEpisodes.length} Episode',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.ytTextSecondary,
                                ),
                              ),
                            ],
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: _storage.getAutoplayNext(),
                            activeTrackColor: AppTheme.ytRed,
                            title: const Text(
                              'Putar episode berikutnya otomatis',
                              style: TextStyle(
                                color: AppTheme.ytTextSecondary,
                                fontSize: 12,
                              ),
                            ),
                            onChanged: (value) async {
                              await _storage.setAutoplayNext(value);
                              if (mounted) setState(() {});
                            },
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 42,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount: _availableEpisodes.length,
                              itemBuilder: (context, index) {
                                final ep = _availableEpisodes[index];
                                final isCurrent =
                                    ep.episodeId == widget.episodeSlug;
                                final watched = _storage.getHistory().where(
                                  (item) =>
                                      item.episodeId == ep.episodeId &&
                                      item.provider == widget.provider,
                                );
                                final history = watched.isEmpty
                                    ? null
                                    : watched.first;

                                return Container(
                                  margin: const EdgeInsets.only(right: 8),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () {
                                      if (!isCurrent) _openEpisode(ep);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isCurrent
                                            ? AppTheme.ytRed
                                            : AppTheme.ytSurfaceElevated,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isCurrent
                                              ? AppTheme.ytRed
                                              : AppTheme.ytBorder,
                                          width: 0.5,
                                        ),
                                      ),
                                      child: Center(
                                        child: Row(
                                          children: [
                                            if (history != null) ...[
                                              Tooltip(
                                                message: history.isCompleted
                                                    ? 'Sudah ditonton'
                                                    : 'Belum selesai ditonton',
                                                child: Icon(
                                                  history.isCompleted
                                                      ? Icons.check_circle
                                                      : Icons.schedule_rounded,
                                                  size: 13,
                                                  color: history.isCompleted
                                                      ? Colors.greenAccent
                                                      : Colors.orangeAccent,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                            ],
                                            Text(
                                              ep.eps != null
                                                  ? 'Ep ${ep.eps}'
                                                  : ep.title,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: isCurrent
                                                    ? Colors.white
                                                    : AppTheme.ytTextPrimary,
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
                          const SizedBox(height: 20),
                        ],

                        // Up Next / Rekomendasi YouTube Feed
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Rekomendasi Terkait',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.ytTextPrimary,
                            ),
                          ),
                        ),

                        if (_animeDetail != null &&
                            _animeDetail!.recommendedAnimeList.isNotEmpty)
                          ..._animeDetail!.recommendedAnimeList.map((rec) {
                            return AnimeVideoCard(item: rec);
                          })
                        else if (_animeDetail == null)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.ytRed,
                              ),
                            ),
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: Text(
                                'Belum ada rekomendasi untuk anime ini.',
                                style: TextStyle(
                                  color: AppTheme.ytTextTertiary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionPill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? AppTheme.ytRed.withValues(alpha: 0.16)
              : AppTheme.ytChipBackground,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isActive ? AppTheme.ytRed : Colors.transparent,
            width: 0.7,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isActive ? AppTheme.ytRed : AppTheme.ytTextPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isActive ? AppTheme.ytRed : AppTheme.ytTextPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NextEpisodeCountdownDialog extends StatefulWidget {
  final String title;
  final int initialSeconds;

  const _NextEpisodeCountdownDialog({
    required this.title,
    required this.initialSeconds,
  });

  @override
  State<_NextEpisodeCountdownDialog> createState() =>
      _NextEpisodeCountdownDialogState();
}

class _NextEpisodeCountdownDialogState
    extends State<_NextEpisodeCountdownDialog> {
  Timer? _timer;
  late int _seconds;

  @override
  void initState() {
    super.initState();
    _seconds = widget.initialSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_seconds <= 1) {
        _timer?.cancel();
        Navigator.pop(context, true);
      } else {
        setState(() => _seconds--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.skip_next_rounded, color: AppTheme.ytRed),
      title: Text('Episode berikutnya dalam $_seconds detik'),
      content: Text(
        widget.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batalkan'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Putar sekarang'),
        ),
      ],
    );
  }
}
