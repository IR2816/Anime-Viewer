import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/anime_model.dart';
import '../theme/app_theme.dart';
import '../utils/image_helper.dart';
import '../utils/player_navigation_guard.dart';

class VideoPlayerEmbed extends StatefulWidget {
  final String? streamUrl;
  final String poster;
  final List<StreamQuality> qualities;
  final Function(StreamServer server)? onServerSelected;
  final String? currentServerName;
  final String? currentQualityName;
  final void Function(Duration position, Duration duration)? onPlaybackProgress;
  final VoidCallback? onPlaybackCompleted;
  final void Function(String message)? onPlaybackError;
  final Duration initialPosition;

  const VideoPlayerEmbed({
    super.key,
    required this.streamUrl,
    required this.poster,
    required this.qualities,
    this.onServerSelected,
    this.currentServerName,
    this.currentQualityName,
    this.onPlaybackProgress,
    this.onPlaybackCompleted,
    this.onPlaybackError,
    this.initialPosition = Duration.zero,
  });

  @override
  State<VideoPlayerEmbed> createState() => _VideoPlayerEmbedState();
}

class _VideoPlayerEmbedState extends State<VideoPlayerEmbed> {
  // ── Native video player (mp4 / m3u8)
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _isNativeLoading = false;
  String? _nativeError;

  // ── WebView player (embed iframes)
  WebViewController? _webController;
  bool _webLoading = true;
  Uri? _webInitialUri;
  bool _webInitialLoadFinished = false;
  int _blockedNavigationCount = 0;
  bool _completionReported = false;
  bool _webErrorReported = false;
  bool _nativeErrorReported = false;
  int _playerGeneration = 0;

  // ── Player mode
  _PlayerMode _mode = _PlayerMode.placeholder;

  @override
  void initState() {
    super.initState();
    if (widget.streamUrl != null && widget.streamUrl!.isNotEmpty) {
      _initPlayer(widget.streamUrl!);
    }
  }

  @override
  void didUpdateWidget(covariant VideoPlayerEmbed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamUrl != widget.streamUrl) {
      _disposeControllers();
      final nextUrl = widget.streamUrl;
      if (nextUrl != null && nextUrl.isNotEmpty) {
        _initPlayer(nextUrl);
      } else if (mounted) {
        setState(() => _mode = _PlayerMode.placeholder);
      }
    }
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  void _disposeControllers() {
    _playerGeneration++;
    _videoController?.removeListener(_reportPlaybackProgress);
    _chewieController?.dispose();
    _videoController?.dispose();
    _chewieController = null;
    _videoController = null;
  }

  void _reportPlaybackProgress() {
    final controller = _videoController;
    if (controller == null) return;
    if (controller.value.hasError && !_nativeErrorReported) {
      _nativeErrorReported = true;
      widget.onPlaybackError?.call(
        'Player native berhenti karena server gagal.',
      );
      return;
    }
    if (!controller.value.isInitialized) return;
    final duration = controller.value.duration;
    if (duration <= Duration.zero) return;
    widget.onPlaybackProgress?.call(controller.value.position, duration);
    if (!_completionReported &&
        controller.value.position >= duration - const Duration(seconds: 2)) {
      _completionReported = true;
      widget.onPlaybackCompleted?.call();
    }
  }

  void _initPlayer(String url) {
    final generation = ++_playerGeneration;
    if (ImageHelper.isDirectStreamUrl(url)) {
      _initNativePlayer(url, generation);
    } else {
      _initWebViewPlayer(url, generation);
    }
  }

  // ────────────────────────────────────────────────
  // NATIVE PLAYER  (video_player + chewie)
  // ────────────────────────────────────────────────
  Future<void> _initNativePlayer(String url, int generation) async {
    if (!mounted) return;
    setState(() {
      _mode = _PlayerMode.native;
      _isNativeLoading = true;
      _nativeError = null;
      _completionReported = false;
      _nativeErrorReported = false;
    });

    VideoPlayerController? pendingController;
    try {
      final uri = Uri.parse(url);
      final ctrl = VideoPlayerController.networkUrl(
        uri,
        httpHeaders: {
          'User-Agent': 'Mozilla/5.0 (AnimeViewer/1.0)',
          'Referer': 'https://otakudesu.cloud/',
        },
      );
      pendingController = ctrl;

      await ctrl.initialize();

      if (!mounted || generation != _playerGeneration) {
        await ctrl.dispose();
        return;
      }

      final resumePosition = widget.initialPosition;
      final duration = ctrl.value.duration;
      if (resumePosition > Duration.zero &&
          resumePosition < duration - const Duration(seconds: 5)) {
        await ctrl.seekTo(resumePosition);
      }

      if (!mounted || generation != _playerGeneration) {
        await ctrl.dispose();
        return;
      }

      final chewie = ChewieController(
        videoPlayerController: ctrl,
        autoPlay: true,
        looping: false,
        allowFullScreen: true,
        allowMuting: true,
        showControls: true,
        materialProgressColors: ChewieProgressColors(
          playedColor: AppTheme.ytRed,
          handleColor: AppTheme.ytRed,
          backgroundColor: Colors.white24,
          bufferedColor: Colors.white38,
        ),
        placeholder: _buildPosterPlaceholder(),
        errorBuilder: (ctx, msg) => _buildErrorWidget(msg),
      );

      setState(() {
        _videoController = ctrl;
        _chewieController = chewie;
        _isNativeLoading = false;
      });
      pendingController = null;
      ctrl.addListener(_reportPlaybackProgress);
    } catch (e) {
      await pendingController?.dispose();
      if (mounted && generation == _playerGeneration) {
        setState(() {
          _isNativeLoading = false;
          _nativeError = e.toString();
        });
        _initWebViewPlayer(url, generation);
      }
    }
  }

  // ────────────────────────────────────────────────
  // WEBVIEW PLAYER  (embed URLs / iframes)
  // ────────────────────────────────────────────────
  void _initWebViewPlayer(String url, int generation) {
    if (!mounted || generation != _playerGeneration) return;
    final isMobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final isWeb = kIsWeb;

    if (!isMobile && !isWeb) {
      setState(() => _mode = _PlayerMode.placeholder);
      return;
    }

    setState(() {
      _mode = _PlayerMode.webview;
      _webLoading = true;
      _blockedNavigationCount = 0;
      _webErrorReported = false;
    });

    try {
      final initialUri = Uri.parse(url);
      _webInitialUri = initialUri;
      _webInitialLoadFinished = false;
      _webController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (mounted && generation == _playerGeneration) {
                setState(() => _webLoading = true);
              }
            },
            onPageFinished: (_) {
              if (generation != _playerGeneration) return;
              _webInitialLoadFinished = true;
              _webController
                  ?.runJavaScript(PlayerNavigationGuard.hardeningScript)
                  .catchError((_) {});
              if (mounted) setState(() => _webLoading = false);
            },
            onWebResourceError: (error) {
              if (generation != _playerGeneration) return;
              if (mounted) setState(() => _webLoading = false);
              if (error.isForMainFrame == true && !_webErrorReported) {
                _webErrorReported = true;
                widget.onPlaybackError?.call('Server embed gagal dimuat.');
              }
            },
            onNavigationRequest: (request) {
              if (generation != _playerGeneration) {
                return NavigationDecision.prevent;
              }
              final requestedUri = Uri.tryParse(request.url);
              final initial = _webInitialUri;
              final allowed =
                  requestedUri != null &&
                  initial != null &&
                  PlayerNavigationGuard.shouldAllowMainFrame(
                    initialUri: initial,
                    requestedUri: requestedUri,
                    initialLoadFinished: _webInitialLoadFinished,
                  );
              if (allowed) return NavigationDecision.navigate;
              if (mounted) {
                setState(() => _blockedNavigationCount++);
              }
              return NavigationDecision.prevent;
            },
          ),
        )
        ..loadRequest(initialUri);
    } catch (_) {
      if (mounted && generation == _playerGeneration) {
        setState(() => _mode = _PlayerMode.placeholder);
      }
    }
  }

  // ────────────────────────────────────────────────
  // HELPERS
  // ────────────────────────────────────────────────
  void _retryInApp() {
    final url = widget.streamUrl;
    if (url == null || url.isEmpty) return;
    _disposeControllers();
    _initPlayer(url);
  }

  void _showServerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.ytSurfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                child: Text(
                  'Pilih Kualitas & Server',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.ytTextPrimary,
                  ),
                ),
              ),
              const Divider(),
              if (widget.qualities.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'Server default aktif',
                      style: TextStyle(color: AppTheme.ytTextSecondary),
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: widget.qualities.length,
                    itemBuilder: (context, qIdx) {
                      final quality = widget.qualities[qIdx];
                      return ExpansionTile(
                        initiallyExpanded: qIdx == 0,
                        leading: const Icon(
                          Icons.high_quality,
                          color: AppTheme.ytRed,
                        ),
                        title: Text(
                          quality.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                        children: quality.serverList.map((server) {
                          final isSelected =
                              widget.currentServerName == server.title;
                          return ListTile(
                            leading: Icon(
                              Icons.dns_outlined,
                              color: isSelected
                                  ? AppTheme.ytRed
                                  : AppTheme.ytTextSecondary,
                              size: 18,
                            ),
                            title: Text(
                              server.title,
                              style: TextStyle(
                                color: isSelected
                                    ? AppTheme.ytRed
                                    : AppTheme.ytTextPrimary,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            trailing: isSelected
                                ? const Icon(
                                    Icons.check_circle,
                                    color: AppTheme.ytRed,
                                    size: 20,
                                  )
                                : const Icon(
                                    Icons.play_arrow,
                                    color: AppTheme.ytTextTertiary,
                                    size: 20,
                                  ),
                            onTap: () {
                              Navigator.pop(ctx);
                              widget.onServerSelected?.call(server);
                            },
                          );
                        }).toList(),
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

  Widget _buildPosterPlaceholder() {
    return Container(
      color: Colors.black,
      child: widget.poster.isNotEmpty
          ? CachedNetworkImage(
              imageUrl: ImageHelper.getProxiedUrl(widget.poster),
              fit: BoxFit.cover,
              errorWidget: (ctx, url, err) => _buildGradientPlaceholder(),
            )
          : _buildGradientPlaceholder(),
    );
  }

  Widget _buildGradientPlaceholder() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
        ),
      ),
      child: const Center(
        child: Icon(
          Icons.movie_creation_outlined,
          size: 48,
          color: Colors.white24,
        ),
      ),
    );
  }

  Widget _buildErrorWidget(String message) {
    return Container(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.white54, size: 36),
            const SizedBox(height: 8),
            const Text(
              'Gagal memuat video',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              style: const TextStyle(color: Colors.white38, fontSize: 10),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _retryInApp,
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text('Coba Putar Lagi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.ytRed,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ────────────────────────────────────────────────
  // BUILD
  // ────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final hasUrl = widget.streamUrl != null && widget.streamUrl!.isNotEmpty;

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        color: Colors.black,
        child: Stack(
          children: [
            // ── Main player area
            _buildPlayerArea(hasUrl),

            // ── Top-right controls overlay (server picker + external open)
            Positioned(
              top: 6,
              right: 6,
              child: Row(
                children: [
                  // Server picker badge
                  GestureDetector(
                    onTap: _showServerSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white24, width: 0.5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.tune, size: 12, color: Colors.white),
                          const SizedBox(width: 4),
                          Text(
                            widget.currentServerName ?? 'Server',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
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
    );
  }

  Widget _buildPlayerArea(bool hasUrl) {
    if (!hasUrl) {
      // No URL yet — show loading placeholder
      return Stack(
        fit: StackFit.expand,
        children: [
          _buildPosterPlaceholder(),
          const Center(child: CircularProgressIndicator(color: AppTheme.ytRed)),
        ],
      );
    }

    switch (_mode) {
      // ── Native video_player + chewie
      case _PlayerMode.native:
        if (_isNativeLoading) {
          return Stack(
            fit: StackFit.expand,
            children: [
              _buildPosterPlaceholder(),
              Container(
                color: Colors.black54,
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: AppTheme.ytRed),
                      SizedBox(height: 12),
                      Text(
                        'Memuat video...',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        if (_nativeError != null || _chewieController == null) {
          return _buildErrorWidget(_nativeError ?? 'Controller tidak tersedia');
        }
        return Chewie(controller: _chewieController!);

      // ── WebView embed
      case _PlayerMode.webview:
        if (_webController == null) {
          return _buildGradientPlaceholder();
        }
        return Stack(
          children: [
            WebViewWidget(controller: _webController!),
            if (_webLoading)
              Container(
                color: Colors.black54,
                child: const Center(
                  child: CircularProgressIndicator(color: AppTheme.ytRed),
                ),
              ),
            if (_blockedNavigationCount > 0)
              Positioned(
                left: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.greenAccent, width: 0.5),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        color: Colors.greenAccent,
                        size: 12,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Pop-up diblokir',
                        style: TextStyle(color: Colors.white, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );

      // ── Placeholder (no supported player)
      case _PlayerMode.placeholder:
        return Stack(
          fit: StackFit.expand,
          children: [
            _buildPosterPlaceholder(),
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: _retryInApp,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.ytRed,
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.ytRed.withValues(alpha: 0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.play_arrow, color: Colors.white, size: 24),
                          SizedBox(width: 8),
                          Text(
                            'Coba Putar di Aplikasi',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Server: ${widget.currentServerName ?? 'Default'}',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        );
    }
  }
}

enum _PlayerMode { native, webview, placeholder }
