import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../widgets/yt_header.dart';
import '../widgets/yt_bottom_nav.dart';
import 'home_screen.dart';
import 'explore_screen.dart';
import 'subscriptions_screen.dart';
import 'library_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentTabIndex = 0;
  String _currentProvider = 'otakudesu';
  final _storage = StorageService();

  @override
  void initState() {
    super.initState();
    _currentProvider = _storage.getSelectedProvider();
    _storage.addListener(_onStorageChange);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showRateLimitNotice());
  }

  @override
  void dispose() {
    _storage.removeListener(_onStorageChange);
    super.dispose();
  }

  void _onStorageChange() {
    final prov = _storage.getSelectedProvider();
    if (prov != _currentProvider && mounted) {
      setState(() => _currentProvider = prov);
    }
  }

  void _onProviderChanged(String newProvider) {
    setState(() => _currentProvider = newProvider);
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
    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      appBar: _currentTabIndex != 3
          ? YtHeader(
              currentProvider: _currentProvider,
              onProviderChanged: _onProviderChanged,
            )
          : null,
      body: IndexedStack(
        index: _currentTabIndex,
        children: [
          HomeScreen(provider: _currentProvider),
          ExploreScreen(
            provider: _currentProvider,
            isActive: _currentTabIndex == 1,
          ),
          SubscriptionsScreen(
            onExploreTap: () => setState(() => _currentTabIndex = 1),
          ),
          LibraryScreen(
            currentProvider: _currentProvider,
            onProviderChanged: _onProviderChanged,
          ),
        ],
      ),
      bottomNavigationBar: YtBottomNav(
        currentIndex: _currentTabIndex,
        onTabSelected: (index) {
          setState(() => _currentTabIndex = index);
        },
      ),
    );
  }
}
