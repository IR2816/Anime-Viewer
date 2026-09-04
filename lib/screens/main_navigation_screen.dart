import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/anime_api_service.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../widgets/yt_header.dart';
import '../widgets/yt_bottom_nav.dart';
import 'home_screen.dart';
import 'explore_screen.dart';
import 'subscriptions_screen.dart';
import 'library_screen.dart';
import 'anime_detail_screen.dart';
import 'watch_screen.dart';
import '../models/anime_model.dart';
import '../models/anime_provider.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentTabIndex = 0;
  String _currentProvider = 'otakudesu';
  final _storage = StorageService();
  final _apiService = AnimeApiService();
  bool _requestGateDialogVisible = false;
  bool _sessionRestoreOffered = false;
  String? _dismissedMiniEpisode;

  @override
  void initState() {
    super.initState();
    _currentTabIndex = _storage.getMainTabIndex();
    _currentProvider = _storage.getSelectedProvider();
    _storage.addListener(_onStorageChange);
    _apiService.addListener(_onApiStateChange);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _showRateLimitNotice();
      await _offerSessionRestore();
    });
  }

  @override
  void dispose() {
    _storage.removeListener(_onStorageChange);
    _apiService.removeListener(_onApiStateChange);
    super.dispose();
  }

  void _onApiStateChange() {
    if (!mounted ||
        !_apiService.isRequestGateActive ||
        _requestGateDialogVisible) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _apiService.isRequestGateActive &&
          !_requestGateDialogVisible) {
        _showRequestGateDialog();
      }
    });
  }

  Future<void> _showRequestGateDialog() async {
    _requestGateDialogVisible = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RateLimitGateDialog(apiService: _apiService),
    );
    _requestGateDialogVisible = false;
    if (mounted && _apiService.isRequestGateActive) {
      _onApiStateChange();
    }
  }

  void _onStorageChange() {
    final prov = _storage.getSelectedProvider();
    if (!mounted) return;
    setState(() {
      if (prov != _currentProvider) _currentProvider = prov;
      final latest = _storage.getHistory().firstOrNull;
      if (latest != null && latest.episodeId != _dismissedMiniEpisode) {
        _dismissedMiniEpisode = null;
      }
    });
  }

  void _openMiniResume(WatchHistoryItem item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WatchScreen(
          episodeSlug: item.episodeId,
          animeTitle: item.animeTitle,
          poster: item.poster,
          animeSlug: item.animeId,
          provider: item.provider,
        ),
      ),
    );
  }

  void _onProviderChanged(String newProvider) {
    setState(() => _currentProvider = newProvider);
  }

  void _selectTab(int index) {
    if (index == _currentTabIndex) return;
    setState(() => _currentTabIndex = index);
    _storage.setMainTabIndex(index);
  }

  Future<void> _offerSessionRestore() async {
    if (!mounted || _sessionRestoreOffered) return;
    _sessionRestoreOffered = true;
    final route = _storage.getLastContentRoute();
    if (route == null) return;
    final type = route['type']?.toString();
    final provider = route['provider']?.toString() ?? _currentProvider;
    final title = route['title']?.toString() ?? 'Sesi terakhir';
    final animeId = route['animeId']?.toString();
    final episodeId = route['episodeId']?.toString();
    final canRestore =
        AnimeProviders.isSelectable(provider) &&
        ((type == 'detail' && animeId?.isNotEmpty == true) ||
            (type == 'watch' && episodeId?.isNotEmpty == true));
    if (!canRestore) {
      await _storage.clearLastContentRoute();
      return;
    }

    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Lanjutkan sesi terakhir?'),
        content: Text(
          type == 'watch'
              ? 'Kembali menonton "$title" dari progress lokal terakhir.'
              : 'Buka kembali detail "$title".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'clear'),
            child: const Text('Hapus'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'later'),
            child: const Text('Nanti'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'restore'),
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
    if (action == 'clear') {
      await _storage.clearLastContentRoute();
      return;
    }
    if (action != 'restore' || !mounted) return;
    final poster = route['poster']?.toString() ?? '';
    if (type == 'watch') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => WatchScreen(
            episodeSlug: episodeId!,
            animeTitle: title,
            poster: poster,
            animeSlug: animeId,
            provider: provider,
          ),
        ),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AnimeDetailScreen(
            item: AnimeItem(
              title: title,
              poster: poster,
              animeId: animeId!,
              provider: provider,
            ),
          ),
        ),
      );
    }
  }

  Future<void> _showRateLimitNotice() async {
    if (_storage.hasAcknowledgedRateLimitNotice() || !mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.ytSurfaceElevated,
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orangeAccent),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Peringatan Rate Limit',
                style: TextStyle(
                  color: AppTheme.ytTextPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'API dibatasi maksimal 50 request per menit. Pelanggaran dapat '
                'mendapatkan 3 kali peringatan sebelum ban permanen.\n\n'
                'Gunakan aplikasi dengan bijak dan jangan melakukan spam. Batas '
                'ini melindungi server dari DDoS dan aktivitas yang mengganggu '
                'pengguna lain.\n\n'
                'Butuh whitelist atau unban gratis? Hubungi kami:',
                style: TextStyle(
                  color: AppTheme.ytTextSecondary,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _openContact('https://t.me/OnlySankaaa'),
                    icon: const Icon(Icons.telegram, size: 18),
                    label: const Text('Telegram'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _openContact('https://www.sankavollerei.web.id/about'),
                    icon: const Icon(Icons.language, size: 18),
                    label: const Text('Kontak'),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              await _storage.acknowledgeRateLimitNotice();
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            style: FilledButton.styleFrom(backgroundColor: AppTheme.ytRed),
            child: const Text('Saya Mengerti'),
          ),
        ],
      ),
    );
  }

  Future<void> _openContact(String url) async {
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat membuka tautan kontak.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final unfinished = _storage.getHistory().where((item) => !item.isCompleted);
    final miniItem = unfinished.isEmpty ? null : unfinished.first;
    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      appBar: YtHeader(
        currentProvider: _currentProvider,
        onProviderChanged: _onProviderChanged,
      ),
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(
              bottom:
                  miniItem != null &&
                      miniItem.episodeId != _dismissedMiniEpisode
                  ? 62
                  : 0,
            ),
            child: IndexedStack(
              index: _currentTabIndex,
              children: [
                HomeScreen(provider: _currentProvider),
                ExploreScreen(
                  provider: _currentProvider,
                  isActive: _currentTabIndex == 1,
                ),
                SubscriptionsScreen(onExploreTap: () => _selectTab(1)),
                LibraryScreen(
                  currentProvider: _currentProvider,
                  onProviderChanged: _onProviderChanged,
                ),
              ],
            ),
          ),
          if (miniItem != null && miniItem.episodeId != _dismissedMiniEpisode)
            Positioned(
              left: 10,
              right: 10,
              bottom: 8,
              child: Material(
                elevation: 10,
                color: AppTheme.ytSurfaceElevated,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _openMiniResume(miniItem),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const SizedBox(
                            width: 48,
                            height: 48,
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: AppTheme.ytRed,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  miniItem.episodeTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Lanjut ${(miniItem.progress * 100).round()}% • tersimpan lokal',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.ytTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Tutup pemutar mini',
                            onPressed: () => setState(
                              () => _dismissedMiniEpisode = miniItem.episodeId,
                            ),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      LinearProgressIndicator(
                        value: miniItem.progress.clamp(0.0, 1.0),
                        minHeight: 2,
                        color: AppTheme.ytRed,
                        backgroundColor: AppTheme.ytBorder,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: YtBottomNav(
        currentIndex: _currentTabIndex,
        onTabSelected: _selectTab,
      ),
    );
  }
}

class _RateLimitGateDialog extends StatefulWidget {
  final AnimeApiService apiService;

  const _RateLimitGateDialog({required this.apiService});

  @override
  State<_RateLimitGateDialog> createState() => _RateLimitGateDialogState();
}

class _RateLimitGateDialogState extends State<_RateLimitGateDialog> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    if (widget.apiService.requestGateSeconds <= 0) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = widget.apiService.requestGateSeconds;
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds.remainder(60).toString().padLeft(2, '0');
    final timerLabel = minutes > 0
        ? '$minutes:$remainingSeconds'
        : '0:$remainingSeconds';

    return PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: AppTheme.ytSurfaceElevated,
        icon: const Icon(
          Icons.shield_outlined,
          color: Colors.orangeAccent,
          size: 40,
        ),
        title: const Text('Request API dijeda', textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Batas aman aplikasi sudah tercapai. Semua request baru ditahan '
              'agar akun dan alamat IP tidak terkena peringatan atau ban.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.ytTextSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              timerLabel,
              style: const TextStyle(
                color: AppTheme.ytTextPrimary,
                fontSize: 34,
                fontWeight: FontWeight.w900,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Slot request berikutnya',
              style: TextStyle(color: AppTheme.ytTextTertiary, fontSize: 11),
            ),
            const SizedBox(height: 16),
            const LinearProgressIndicator(
              color: Colors.orangeAccent,
              backgroundColor: AppTheme.ytChipBackground,
            ),
          ],
        ),
      ),
    );
  }
}
