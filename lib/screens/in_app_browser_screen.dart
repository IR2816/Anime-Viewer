import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/anime_api_service.dart';
import '../theme/app_theme.dart';
import '../utils/player_navigation_guard.dart';
import 'downloads_screen.dart';

enum _DownloadCatchAction { animeTube, copyForAdm }

class InAppBrowserScreen extends StatefulWidget {
  final String url;
  final String title;
  final String quality;
  final String provider;
  final String episodeId;

  const InAppBrowserScreen({
    super.key,
    required this.url,
    required this.title,
    this.quality = 'Video',
    this.provider = 'otakudesu',
    this.episodeId = '',
  });

  @override
  State<InAppBrowserScreen> createState() => _InAppBrowserScreenState();
}

class _InAppBrowserScreenState extends State<InAppBrowserScreen> {
  final _api = AnimeApiService();
  late final WebViewController _controller;
  int _progress = 0;
  int _blocked = 0;
  bool _isCatching = false;
  String? _allowedNavigationOnce;
  DateTime? _lastBrowserUserAction;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppTheme.ytBackground)
      ..addJavaScriptChannel(
        'AdmDownloadChannel',
        onMessageReceived: (message) => _handleCaughtUrl(message.message),
      )
      ..addJavaScriptChannel(
        'AdmNavigationChannel',
        onMessageReceived: (_) => _lastBrowserUserAction = DateTime.now(),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageFinished: (_) {
            _controller
                .runJavaScript(PlayerNavigationGuard.browserHardeningScript)
                .catchError((_) {});
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;

            if (_allowedNavigationOnce == request.url) {
              _allowedNavigationOnce = null;
              return NavigationDecision.navigate;
            }

            if (_hasRecentBrowserUserAction && _isDownloadTriggerUrl(uri)) {
              _promptAdmCatchDialog(request.url, continueOnDismiss: true);
              return NavigationDecision.prevent;
            }

            final allowed =
                ({
                  'http',
                  'https',
                  'about',
                  'data',
                  'blob',
                }.contains(uri.scheme)) &&
                !PlayerNavigationGuard.isBlockedHost(uri.host);
            if (allowed) return NavigationDecision.navigate;
            if (mounted) setState(() => _blocked++);
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  bool _isDownloadTriggerUrl(Uri uri) {
    return PlayerNavigationGuard.isDownloadCandidate(uri);
  }

  bool get _hasRecentBrowserUserAction {
    final actionAt = _lastBrowserUserAction;
    return actionAt != null &&
        DateTime.now().difference(actionAt) < const Duration(seconds: 12);
  }

  void _handleCaughtUrl(String value) {
    var uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.hasScheme ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        PlayerNavigationGuard.isBlockedHost(uri.host)) {
      return;
    }
    uri = PlayerNavigationGuard.directDownloadForPage(uri) ?? uri;
    _promptAdmCatchDialog(uri.toString(), continueOnDismiss: true);
  }

  Future<void> _promptAdmCatchDialog(
    String targetUrl, {
    bool continueOnDismiss = false,
  }) async {
    if (_isCatching || !mounted) return;
    setState(() => _isCatching = true);

    _DownloadCatchAction? action;
    var dialogFailed = false;
    try {
      action = await showDialog<_DownloadCatchAction>(
        context: context,
        barrierDismissible: true,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.ytSurfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.download_for_offline, color: AppTheme.ytRed, size: 24),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Tautan Unduhan Terdeteksi',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.ytTextPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _infoItem('Kualitas', widget.quality),
                    const SizedBox(height: 4),
                    _infoItem('Provider', widget.provider.toUpperCase()),
                    const SizedBox(height: 4),
                    _infoItem('Lokasi', 'Download/AnimeTube'),
                    const SizedBox(height: 6),
                    Text(
                      'URL: $targetUrl',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.ytTextTertiary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Lanjutkan Browser'),
            ),
            TextButton.icon(
              onPressed: () =>
                  Navigator.pop(ctx, _DownloadCatchAction.copyForAdm),
              icon: const Icon(Icons.copy, size: 17),
              label: const Text('Salin untuk ADM'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.ytRed),
              onPressed: () =>
                  Navigator.pop(ctx, _DownloadCatchAction.animeTube),
              icon: const Icon(Icons.download, size: 18),
              label: const Text('Download di AnimeTube'),
            ),
          ],
        ),
      );
    } catch (_) {
      dialogFailed = true;
    } finally {
      if (mounted) {
        setState(() => _isCatching = false);
      } else {
        _isCatching = false;
      }
    }

    if (!mounted || dialogFailed) return;
    if (action == null) {
      if (continueOnDismiss) {
        _allowedNavigationOnce = targetUrl;
        try {
          await _controller.loadRequest(Uri.parse(targetUrl));
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Halaman tujuan gagal dibuka.')),
            );
          }
        }
      }
      return;
    }
    if (action == _DownloadCatchAction.copyForAdm) {
      await Clipboard.setData(ClipboardData(text: targetUrl));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tautan disalin untuk ADM.')),
        );
      }
      return;
    }

    try {
      final referer = await _controller.currentUrl();
      final enqueued = await _api.enqueueMediaDownload(
        url: targetUrl,
        title: widget.title,
        quality: widget.quality,
        provider: widget.provider,
        episodeId: widget.episodeId,
        referer: referer,
      );

      if (!mounted) return;

      if (enqueued) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Unduhan ditambahkan ke Download Manager AnimeTube.',
            ),
            backgroundColor: Colors.green,
            action: SnackBarAction(
              label: 'LIHAT',
              textColor: Colors.white,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DownloadsScreen()),
              ),
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AnimeApiService.readableError(error))),
        );
      }
    }
  }

  Widget _infoItem(String label, String value) {
    return Row(
      children: [
        SizedBox(
          width: 72,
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

  Future<void> _manualCapture() async {
    String? currentUrl;
    try {
      final result = await _controller.runJavaScriptReturningResult(r'''
(() => {
  const selectors = [
    '#uc-download-link[href]', 'a[data-download-url]', 'a[download]',
    'a[href*="export=download"]', 'a[href*="confirm="]',
    'a[href$=".mp4"]', 'a[href$=".mkv"]', 'a[href$=".webm"]',
    'iframe[src*="pixeldrain.com/u/"]'
  ];
  for (const selector of selectors) {
    const node = document.querySelector(selector);
    if (node && node.href) return node.href;
  }
  return location.href;
})()
''');
      currentUrl = result.toString();
      if (currentUrl.startsWith('"') && currentUrl.endsWith('"')) {
        currentUrl = currentUrl.substring(1, currentUrl.length - 1);
      }
    } catch (_) {
      currentUrl = await _controller.currentUrl();
    }
    if (currentUrl == null || currentUrl.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tautan halaman belum dapat ditangkap.'),
          ),
        );
      }
      return;
    }
    var uri = Uri.tryParse(currentUrl);
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        PlayerNavigationGuard.isBlockedHost(uri.host)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tautan halaman tidak dapat diunduh.')),
        );
      }
      return;
    }
    uri = PlayerNavigationGuard.directDownloadForPage(uri) ?? uri;
    await _promptAdmCatchDialog(uri.toString());
  }

  Future<void> _copyUrl() async {
    final url = await _controller.currentUrl() ?? widget.url;
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Tautan halaman disalin.')));
    }
  }

  Future<void> _openExternal() async {
    final url = await _controller.currentUrl() ?? widget.url;
    final uri = Uri.tryParse(url);
    if (uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
    await _copyUrl();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            ),
            Text(
              _blocked > 0
                  ? 'Ad Shield • $_blocked diblokir • Lewati Shortlink'
                  : 'Ad Shield Aktif • Lewati Shortlink',
              style: const TextStyle(fontSize: 10, color: Colors.greenAccent),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tangkap unduhan',
            style: IconButton.styleFrom(
              backgroundColor: AppTheme.ytRed.withValues(alpha: 0.2),
            ),
            onPressed: _manualCapture,
            icon: const Icon(Icons.downloading, color: AppTheme.ytRed),
          ),
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _controller.reload,
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'capture') _manualCapture();
              if (value == 'copy') _copyUrl();
              if (value == 'external') _openExternal();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'capture',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.downloading, color: AppTheme.ytRed),
                  title: Text('Tangkap unduhan'),
                ),
              ),
              PopupMenuItem(
                value: 'copy',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.copy),
                  title: Text('Salin link'),
                ),
              ),
              PopupMenuItem(
                value: 'external',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.open_in_browser),
                  title: Text('Buka di browser eksternal'),
                ),
              ),
            ],
          ),
        ],
        bottom: _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(
                  value: _progress / 100,
                  color: AppTheme.ytRed,
                  minHeight: 2,
                ),
              )
            : null,
      ),
      body: Column(
        children: [
          Expanded(child: WebViewWidget(controller: _controller)),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.ytRed,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: _isCatching ? null : _manualCapture,
                icon: const Icon(Icons.bolt),
                label: const Text('Tangkap Unduhan Halaman Ini'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
