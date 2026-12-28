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
  final String? poster;
  final bool batchDownload;
  final String? fileExtensionHint;
  final String? downloadVariant;

  const InAppBrowserScreen({
    super.key,
    required this.url,
    required this.title,
    this.quality = 'Video',
    this.provider = 'otakudesu',
    this.episodeId = '',
    this.poster,
    this.batchDownload = false,
    this.fileExtensionHint,
    this.downloadVariant,
  });

  @override
  State<InAppBrowserScreen> createState() => _InAppBrowserScreenState();
}

class _InAppBrowserScreenState extends State<InAppBrowserScreen> {
  final _api = AnimeApiService();
  late final WebViewController _controller;
  int _progress = 0;
  int _blocked = 0;
  int _malwareBlocked = 0;
  bool _isCatching = false;
  bool _canGoBack = false;
  bool _canGoForward = false;
  String _currentUrl = '';
  String? _allowedNavigationOnce;
  DateTime? _lastBrowserUserAction;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.url;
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
          onPageStarted: (url) {
            if (mounted) setState(() => _currentUrl = url);
          },
          onPageFinished: (url) async {
            _controller
                .runJavaScript(PlayerNavigationGuard.browserHardeningScript)
                .catchError((_) {});
            final canBack = await _controller.canGoBack();
            final canForward = await _controller.canGoForward();
            if (mounted) {
              setState(() {
                _currentUrl = url;
                _canGoBack = canBack;
                _canGoForward = canForward;
              });
            }
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;

            if (_allowedNavigationOnce == request.url) {
              _allowedNavigationOnce = null;
              return NavigationDecision.navigate;
            }

            // Block potentially malicious executable/installer downloads.
            if (PlayerNavigationGuard.isDangerousDownload(uri)) {
              if (mounted) {
                setState(() {
                  _blocked++;
                  _malwareBlocked++;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    backgroundColor: AppTheme.ytRedDark,
                    content: Text(
                      'File berbahaya (.apk/.exe/installer) diblokir demi keamanan perangkat.',
                    ),
                  ),
                );
              }
              return NavigationDecision.prevent;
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
    if (PlayerNavigationGuard.isDangerousDownload(uri)) {
      if (mounted) {
        setState(() {
          _blocked++;
          _malwareBlocked++;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.ytRedDark,
            content: Text(
              'Tautan file berbahaya diblokir otomatis oleh Pelindung Keamanan.',
            ),
          ),
        );
      }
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
          scrollable: true,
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
                    if (widget.batchDownload)
                      const Text(
                        'File batch, bukan streaming. Format yang belum diketahui disimpan sebagai .bin; ubah ekstensi sesuai file asli bila diperlukan.',
                      ),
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
        poster: widget.poster,
        batchDownload: widget.batchDownload,
        fileExtensionHint: widget.fileExtensionHint,
        downloadVariant: widget.downloadVariant,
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
    final parsed = Uri.tryParse(_currentUrl);
    final isHttps = parsed?.scheme == 'https';
    final hostLabel = parsed?.host.isNotEmpty == true
        ? parsed!.host
        : 'Memuat...';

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
            Row(
              children: [
                Icon(
                  isHttps ? Icons.lock_rounded : Icons.warning_amber_rounded,
                  size: 11,
                  color: isHttps ? AppTheme.success : AppTheme.brandGold,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    _blocked > 0
                        ? '$hostLabel • $_blocked diblokir'
                        : '$hostLabel • Shield Aktif',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: isHttps ? AppTheme.success : AppTheme.brandGold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Buka di browser pilihan',
            onPressed: _openExternal,
            icon: const Icon(Icons.open_in_browser_rounded),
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
                  title: Text('Buka di browser pilihan'),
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
          if (_malwareBlocked > 0)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: AppTheme.ytRedDark.withValues(alpha: 0.2),
              child: Row(
                children: [
                  const Icon(
                    Icons.shield_rounded,
                    size: 16,
                    color: AppTheme.ytRed,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$_malwareBlocked file/tautan berisiko malware berhasil diblokir.',
                      style: const TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: WebViewWidget(controller: _controller)),
          Container(
            decoration: const BoxDecoration(
              color: AppTheme.glassChrome,
              border: Border(
                top: BorderSide(color: AppTheme.ytBorder, width: 0.6),
              ),
            ),
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(8, 8, 12, 10),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Halaman sebelumnya',
                    onPressed: _canGoBack
                        ? () async {
                            await _controller.goBack();
                            final back = await _controller.canGoBack();
                            final fwd = await _controller.canGoForward();
                            if (mounted) {
                              setState(() {
                                _canGoBack = back;
                                _canGoForward = fwd;
                              });
                            }
                          }
                        : null,
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Halaman berikutnya',
                    onPressed: _canGoForward
                        ? () async {
                            await _controller.goForward();
                            final back = await _controller.canGoBack();
                            final fwd = await _controller.canGoForward();
                            if (mounted) {
                              setState(() {
                                _canGoBack = back;
                                _canGoForward = fwd;
                              });
                            }
                          }
                        : null,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.ytRed,
                        minimumSize: const Size(48, 46),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                      ),
                      onPressed: _isCatching ? null : _manualCapture,
                      icon: const Icon(Icons.bolt_rounded, size: 19),
                      label: const Text(
                        'Tangkap Unduhan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
