import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../services/player_backend_service.dart';
import '../services/anime_api_service.dart';
import '../services/picture_in_picture_service.dart';
import '../services/backup_file_service.dart';
import '../widgets/provider_picker_sheet.dart';
import '../widgets/settings_search_list.dart';
import 'local_library_screen.dart';
import 'storage_center_screen.dart';
import 'download_credits_screen.dart';
import '../utils/local_diagnostics.dart';

/// All app-wide preferences use the existing local service contracts.
class SettingsScreen extends StatefulWidget {
  final String currentProvider;
  final ValueChanged<String> onProviderChanged;
  const SettingsScreen({
    super.key,
    required this.currentProvider,
    required this.onProviderChanged,
  });
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _storage = StorageService();
  final _apiService = AnimeApiService();
  late String _currentProvider;
  @override
  void initState() {
    super.initState();
    _currentProvider = widget.currentProvider;
    _storage.addListener(_onUpdate);
    _apiService.addListener(_onUpdate);
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _storage.removeListener(_onUpdate);
    _apiService.removeListener(_onUpdate);
    super.dispose();
  }

  String _providerHealthLabel(String provider) {
    final data = _storage.getProviderHealth()[provider];
    if (data == null) return 'Belum ada data lokal';
    final success = (data['successes'] as num?)?.toInt() ?? 0;
    final failure = (data['failures'] as num?)?.toInt() ?? 0;
    if (failure >= 3 && failure > success) return 'Sering gagal';
    if (failure > 0) return 'Perlu dipantau';
    return 'Normal';
  }

  Future<void> _copyDiagnostics() async {
    final category = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Kategori masalah'),
        children: [
          for (final category in issueCategories)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, category),
              child: Text(category),
            ),
        ],
      ),
    );
    if (!mounted || category == null) return;
    final health = _storage.getProviderHealth()[_currentProvider] ?? {};
    final report = localDiagnosticReport(
      provider: _currentProvider,
      category: category,
      requests: _apiService.usedRequestsInWindow,
      cacheEntries: _apiService.cacheSize,
      failures: (health['failures'] as num?)?.toInt() ?? 0,
    );
    final copy = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pratinjau laporan'),
        content: SingleChildScrollView(child: SelectableText(report)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Salin laporan'),
          ),
        ],
      ),
    );
    if (copy != true) return;
    await Clipboard.setData(ClipboardData(text: report));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Laporan disalin, tidak dikirim otomatis.'),
        ),
      );
    }
  }

  Future<void> _copyBackup() async {
    try {
      final fingerprint = _storage.backupCollectionFingerprint();
      final backup = await _storage.exportBackup();
      await Clipboard.setData(ClipboardData(text: backup));
      await _storage.markBackupSaved(fingerprint);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Backup disalin. Simpan teks ini di tempat aman.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup belum dapat dibuat.')),
      );
    }
  }

  Future<void> _restoreBackupFromClipboard() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final rawBackup = clipboard?.text?.trim() ?? '';
    if (!mounted) return;
    if (rawBackup.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard tidak berisi teks backup.')),
      );
      return;
    }

    await _restoreBackup(rawBackup);
  }

  Future<void> _exportBackupFile() async {
    try {
      final fingerprint = _storage.backupCollectionFingerprint();
      final backup = await _storage.exportBackup();
      final saved = await BackupFileService.exportBackup(backup);
      if (saved) await _storage.markBackupSaved(fingerprint);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'File backup berhasil disimpan.'
                : 'Penyimpanan file dibatalkan atau belum didukung.',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'File backup belum dapat disimpan. Pengingat tetap aktif.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _restoreBackupFromFile() async {
    final rawBackup = await BackupFileService.importBackup();
    if (!mounted || rawBackup == null || rawBackup.trim().isEmpty) return;
    await _restoreBackup(rawBackup.trim());
  }

  Future<void> _restoreBackup(String rawBackup) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.ytSurfaceElevated,
        title: const Text(
          'Pulihkan data lokal?',
          style: TextStyle(color: AppTheme.ytTextPrimary),
        ),
        content: const Text(
          'Koleksi, riwayat, Tonton Nanti, Like, provider, dan riwayat pencarian saat ini akan diganti dengan isi backup.',
          style: TextStyle(color: AppTheme.ytTextSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.ytRed),
            child: const Text('Pulihkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final result = await _storage.importBackup(rawBackup);
      widget.onProviderChanged(_storage.getSelectedProvider());
      await PictureInPictureService().setPrivacyShield(
        _storage.getPrivacyShieldEnabled(),
      );
      await PictureInPictureService().configure(
        _storage.getPictureInPictureEnabled(),
      );
      await _apiService.configureDownloadPolicy();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Data dipulihkan: ${result.subscriptions} koleksi, ${result.watchLater} Tonton Nanti, ${result.history} riwayat.',
          ),
        ),
      );
    } on FormatException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data belum dapat dipulihkan.')),
      );
    }
  }

  Future<void> _showHomeSectionOrder() async {
    final labels = <String, String>{
      'continue': 'Lanjut nonton',
      'spotlight': 'Pilihan minggu ini',
      'feed': 'Rilis terbaru',
    };
    final order = _storage.getHomeSectionOrder();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Urutan Beranda'),
          content: SizedBox(
            width: 360,
            height: 230,
            child: ReorderableListView.builder(
              itemCount: order.length,
              onReorder: (oldIndex, newIndex) {
                if (newIndex > oldIndex) newIndex--;
                final value = order.removeAt(oldIndex);
                order.insert(newIndex, value);
                setDialogState(() {});
              },
              itemBuilder: (context, index) => ListTile(
                key: ValueKey(order[index]),
                leading: const Icon(Icons.drag_handle_rounded),
                title: Text(labels[order[index]] ?? order[index]),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                await _storage.setHomeSectionOrder(order);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showBackupSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.ytSurfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text(
                  'Cadangkan & Pulihkan',
                  style: TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Backup hanya berisi data lokal AnimeTube, tanpa password atau credential.',
                  style: TextStyle(color: AppTheme.ytTextSecondary),
                ),
              ),
              if (BackupFileService.isSupported) ...[
                ListTile(
                  leading: const Icon(
                    Icons.file_upload_outlined,
                    color: AppTheme.brandCyan,
                  ),
                  title: const Text(
                    'Simpan sebagai file backup',
                    style: TextStyle(color: AppTheme.ytTextPrimary),
                  ),
                  subtitle: const Text(
                    'Pilih folder tujuan melalui document picker Android.',
                    style: TextStyle(color: AppTheme.ytTextSecondary),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _exportBackupFile();
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.file_download_outlined,
                    color: AppTheme.brandCyan,
                  ),
                  title: const Text(
                    'Pulihkan dari file backup',
                    style: TextStyle(color: AppTheme.ytTextPrimary),
                  ),
                  subtitle: const Text(
                    'Pilih file .animetube-backup yang pernah disimpan.',
                    style: TextStyle(color: AppTheme.ytTextSecondary),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _restoreBackupFromFile();
                  },
                ),
              ],
              ListTile(
                leading: const Icon(
                  Icons.copy_all_outlined,
                  color: AppTheme.ytRed,
                ),
                title: const Text(
                  'Salin backup sebagai JSON',
                  style: TextStyle(color: AppTheme.ytTextPrimary),
                ),
                subtitle: const Text(
                  'Tempelkan ke catatan atau kirim ke perangkat baru.',
                  style: TextStyle(color: AppTheme.ytTextSecondary),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _copyBackup();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.settings_backup_restore,
                  color: AppTheme.ytRed,
                ),
                title: const Text(
                  'Pulihkan dari clipboard',
                  style: TextStyle(color: AppTheme.ytTextPrimary),
                ),
                subtitle: const Text(
                  'Salin seluruh JSON backup sebelum memilih opsi ini.',
                  style: TextStyle(color: AppTheme.ytTextSecondary),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _restoreBackupFromClipboard();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final serverCooldown = _apiService.serverCooldownSeconds;
    return Scaffold(
      appBar: AppBar(title: const Text('Setelan')),
      body: SafeArea(
        top: false,
        child: SettingsSearchList(
          key: const PageStorageKey('settings-list'),
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            ListTile(
              leading: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTheme.brandPurple.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.storage_rounded,
                  color: AppTheme.brandPurple,
                  size: 20,
                ),
              ),
              title: const Text(
                'Pusat penyimpanan',
                style: TextStyle(
                  color: AppTheme.ytTextPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: const Text(
                'Ukuran cache, video terbesar, dan hapus file pilihan',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const StorageCenterScreen()),
              ),
            ),
            ListTile(
              leading: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTheme.brandCyan.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.offline_pin_rounded,
                  color: AppTheme.brandCyan,
                  size: 20,
                ),
              ),
              title: const Text(
                'Perpustakaan offline',
                style: TextStyle(
                  color: AppTheme.ytTextPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: const Text(
                'Video unduhan, koleksi, dan detail lokal tanpa API',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LocalLibraryScreen()),
              ),
            ),
            if (_storage.shouldRemindBackup)
              ListTile(
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppTheme.brandGold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.backup_rounded,
                    color: AppTheme.brandGold,
                    size: 20,
                  ),
                ),
                title: const Text('Saatnya mencadangkan koleksi'),
                subtitle: const Text(
                  'Ada perubahan lokal sejak backup terakhir. Ketuk untuk backup.',
                ),
                onTap: _showBackupSheet,
                trailing: IconButton(
                  tooltip: 'Ingatkan 7 hari lagi',
                  icon: const Icon(Icons.snooze),
                  onPressed: _storage.snoozeBackupReminder,
                ),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Text(
                'Atur pengalaman menontonmu. Preferensi disimpan di perangkat ini.',
                style: TextStyle(color: AppTheme.ytTextSecondary),
              ),
            ),
            // Settings & Provider Section
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'Pengaturan Sumber & API',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ytTextPrimary,
                ),
              ),
            ),

            ListTile(
              leading: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTheme.ytRed.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.dns_rounded,
                  color: AppTheme.ytRed,
                  size: 20,
                ),
              ),
              title: const Text(
                'Ganti Sumber Anime',
                style: TextStyle(
                  color: AppTheme.ytTextPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                'Sedang aktif: ${AnimeProviders.byId(_currentProvider).name}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.ytTextSecondary,
                ),
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: AppTheme.ytTextSecondary,
              ),
              onTap: () async {
                final selected = await showProviderPicker(
                  context,
                  currentProvider: _currentProvider,
                );
                if (selected == null || selected == _currentProvider) {
                  return;
                }
                if (!mounted) return;
                setState(() => _currentProvider = selected);
                widget.onProviderChanged(selected);
                await _storage.setSelectedProvider(selected);
              },
            ),

            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.ytSurfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.ytBorder, width: 0.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        color: Colors.greenAccent,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Perlindungan Rate Limit (50 Req/Menit)',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppTheme.ytTextPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (serverCooldown > 0
                                      ? Colors.orange
                                      : Colors.green)
                                  .withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          serverCooldown > 0
                              ? 'JEDA ${serverCooldown}d'
                              : 'AMAN',
                          style: TextStyle(
                            color: serverCooldown > 0
                                ? Colors.orangeAccent
                                : Colors.greenAccent,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: _apiService.usedRequestsInWindow / 45.0,
                    backgroundColor: AppTheme.ytBackground,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _apiService.usedRequestsInWindow > 35
                          ? Colors.orangeAccent
                          : Colors.greenAccent,
                    ),
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Terpakai: ${_apiService.usedRequestsInWindow}/45 req (Window 60d)',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.ytTextSecondary,
                        ),
                      ),
                      Text(
                        'Sisa: ${_apiService.remainingRequests} req',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.greenAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '• Otomatis membatasi request & auto-delay jika mencapai batas\n• Cache aktif: ${_apiService.cacheSize} request (hemat kuota & respon instan)',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.ytTextTertiary,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),

            ListTile(
              leading: const Icon(Icons.view_quilt_outlined),
              title: const Text('Atur urutan Beranda'),
              subtitle: const Text('Susun Lanjut Nonton, spotlight, dan feed.'),
              trailing: const Icon(Icons.drag_handle_rounded),
              onTap: _showHomeSectionOrder,
            ),
            ListTile(
              leading: const Icon(
                Icons.cleaning_services_outlined,
                color: AppTheme.ytTextPrimary,
              ),
              title: const Text(
                'Bersihkan Cache API',
                style: TextStyle(color: AppTheme.ytTextPrimary),
              ),
              subtitle: const Text(
                'Menghapus data sementara untuk mengambil konten segar',
                style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
              ),
              onTap: () {
                _apiService.clearCache();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Cache API berhasil dibersihkan!'),
                  ),
                );
                setState(() {});
              },
            ),
            ExpansionTile(
              key: const PageStorageKey('settings-playback'),
              leading: const Icon(Icons.play_circle_outline),
              title: const Text('Pemutaran'),
              subtitle: const Text('Autoplay, kualitas, dan timer episode'),
              children: [
                if (PlayerBackendService.supported)
                  SwitchListTile.adaptive(
                    secondary: const Icon(Icons.video_settings),
                    title: const Text('Player media_kit (eksperimental)'),
                    subtitle: Text(
                      'Untuk video langsung dan file lokal, bukan iframe. '
                      'Tutup penuh lalu buka aplikasi untuk menerapkan. '
                      'Aktif sekarang: ${PlayerBackendService.mediaKitActive ? 'media_kit' : 'player bawaan'}.',
                    ),
                    value: _storage.getMediaKitEnabled(),
                    onChanged: _storage.setMediaKitEnabled,
                  ),
                SwitchListTile.adaptive(
                  secondary: const Icon(
                    Icons.skip_next_outlined,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text(
                    'Autoplay episode berikutnya',
                    style: TextStyle(color: AppTheme.ytTextPrimary),
                  ),
                  subtitle: const Text(
                    'Aktif jika daftar episode sudah tersedia.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.ytTextSecondary,
                    ),
                  ),
                  value: _storage.getAutoplayNext(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: _storage.setAutoplayNext,
                ),
                ListTile(
                  leading: const Icon(
                    Icons.timer_outlined,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Countdown episode berikutnya'),
                  subtitle: Text(
                    _storage.getNextEpisodeCountdown() == 0
                        ? 'Langsung putar tanpa konfirmasi'
                        : '${_storage.getNextEpisodeCountdown()} detik untuk membatalkan',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final selected = await showDialog<int>(
                      context: context,
                      builder: (dialogContext) => SimpleDialog(
                        title: const Text('Countdown autoplay'),
                        children: [
                          for (final seconds in const [0, 3, 5, 10, 15])
                            ListTile(
                              title: Text(
                                seconds == 0
                                    ? 'Tanpa countdown'
                                    : '$seconds detik',
                              ),
                              trailing:
                                  _storage.getNextEpisodeCountdown() == seconds
                                  ? const Icon(Icons.check_rounded)
                                  : null,
                              onTap: () =>
                                  Navigator.pop(dialogContext, seconds),
                            ),
                        ],
                      ),
                    );
                    if (selected != null) {
                      await _storage.setNextEpisodeCountdown(selected);
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.high_quality_rounded,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Kualitas stream default'),
                  subtitle: Text(
                    _storage.getPreferredQuality() == 'auto'
                        ? 'Otomatis dari server'
                        : _storage.getPreferredQuality(),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final selected = await showDialog<String>(
                      context: context,
                      builder: (dialogContext) => SimpleDialog(
                        title: const Text('Kualitas pilihan'),
                        children: [
                          for (final quality in const [
                            'auto',
                            '360p',
                            '480p',
                            '720p',
                            '1080p',
                          ])
                            ListTile(
                              title: Text(
                                quality == 'auto' ? 'Otomatis' : quality,
                              ),
                              trailing:
                                  _storage.getPreferredQuality() == quality
                                  ? const Icon(Icons.check_rounded)
                                  : null,
                              onTap: () =>
                                  Navigator.pop(dialogContext, quality),
                            ),
                        ],
                      ),
                    );
                    if (selected != null) {
                      await _storage.setPreferredQuality(selected);
                    }
                  },
                ),
                SwitchListTile.adaptive(
                  secondary: const Icon(
                    Icons.data_saver_on_rounded,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Mode hemat data'),
                  subtitle: const Text(
                    'Pilih kualitas terendah saat Auto dan kurangi cache gambar memori.',
                  ),
                  value: _storage.getDataSaverEnabled(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: _storage.setDataSaverEnabled,
                ),
              ],
            ),
            ExpansionTile(
              key: const PageStorageKey('settings-downloads'),
              leading: const Icon(Icons.download_outlined),
              title: const Text('Unduhan & penyimpanan'),
              subtitle: const Text('Wi-Fi, antrean, dan ruang perangkat'),
              children: [
                SwitchListTile.adaptive(
                  secondary: const Icon(
                    Icons.wifi_rounded,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Download hanya melalui Wi-Fi'),
                  subtitle: const Text(
                    'Antrean menunggu Wi-Fi tanpa gagal atau memakai data seluler.',
                  ),
                  value: _storage.getWifiOnlyDownloads(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: _storage.setWifiOnlyDownloads,
                ),
                ListTile(
                  leading: const Icon(
                    Icons.replay_rounded,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Retry download otomatis'),
                  subtitle: Text(
                    '${_storage.getDownloadRetries()} kali dengan jeda bertahap',
                  ),
                  trailing: DropdownButton<int>(
                    value: _storage.getDownloadRetries(),
                    items: [
                      for (var value = 0; value <= 5; value++)
                        DropdownMenuItem(value: value, child: Text('$value')),
                    ],
                    onChanged: (value) {
                      if (value != null) _storage.setDownloadRetries(value);
                    },
                  ),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.low_priority_rounded,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Download bersamaan'),
                  subtitle: const Text(
                    'Batasi antrean agar perangkat tetap responsif.',
                  ),
                  trailing: DropdownButton<int>(
                    value: _storage.getDownloadConcurrency(),
                    items: [
                      for (var value = 1; value <= 3; value++)
                        DropdownMenuItem(value: value, child: Text('$value')),
                    ],
                    onChanged: (value) async {
                      if (value == null) return;
                      await _storage.setDownloadConcurrency(value);
                      await _apiService.configureDownloadPolicy();
                    },
                  ),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.storage_rounded,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Sisa ruang minimum'),
                  subtitle: Text(
                    'Download baru ditahan jika ruang bebas kurang dari ${_storage.getMinimumFreeSpaceMb()} MB.',
                  ),
                  trailing: DropdownButton<int>(
                    value: _storage.getMinimumFreeSpaceMb(),
                    items: const [
                      DropdownMenuItem(value: 256, child: Text('256 MB')),
                      DropdownMenuItem(value: 512, child: Text('512 MB')),
                      DropdownMenuItem(value: 1024, child: Text('1 GB')),
                      DropdownMenuItem(value: 2048, child: Text('2 GB')),
                    ],
                    onChanged: (value) async {
                      if (value == null) return;
                      await _storage.setMinimumFreeSpaceMb(value);
                      await _apiService.configureDownloadPolicy();
                    },
                  ),
                ),
                SwitchListTile.adaptive(
                  secondary: const Icon(
                    Icons.auto_delete_outlined,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Hapus download setelah selesai ditonton'),
                  subtitle: const Text(
                    'Opt-in: file episode dihapus saat progress mencapai 90%.',
                  ),
                  value: _storage.getAutoDeleteWatchedDownloads(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: _storage.setAutoDeleteWatchedDownloads,
                ),
              ],
            ),
            ExpansionTile(
              key: const PageStorageKey('settings-appearance'),
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Tampilan & aksesibilitas'),
              subtitle: const Text('Teks, kontras, animasi, dan subtitle'),
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.text_fields_rounded,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Ukuran teks aplikasi'),
                  subtitle: Slider(
                    value: _storage.getTextScale(),
                    min: 0.9,
                    max: 1.3,
                    divisions: 4,
                    label: '${(_storage.getTextScale() * 100).round()}%',
                    onChanged: _storage.setTextScale,
                  ),
                ),
                SwitchListTile.adaptive(
                  secondary: const Icon(Icons.contrast_rounded),
                  title: const Text('Kontras tinggi'),
                  subtitle: const Text(
                    'Perjelas permukaan, garis, dan kontrol.',
                  ),
                  value: _storage.getHighContrastEnabled(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: _storage.setHighContrastEnabled,
                ),
                SwitchListTile.adaptive(
                  secondary: const Icon(Icons.motion_photos_off_outlined),
                  title: const Text('Kurangi animasi'),
                  subtitle: const Text(
                    'Mengurangi transisi untuk kenyamanan dan performa.',
                  ),
                  value: _storage.getReduceMotionEnabled(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: _storage.setReduceMotionEnabled,
                ),
                SwitchListTile.adaptive(
                  secondary: const Icon(Icons.touch_app_outlined),
                  title: const Text('Target sentuh besar'),
                  subtitle: const Text(
                    'Memberi ruang lebih besar pada tombol dan pilihan.',
                  ),
                  value: _storage.getLargeTouchTargetsEnabled(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: _storage.setLargeTouchTargetsEnabled,
                ),
                ListTile(
                  leading: const Icon(Icons.subtitles_outlined),
                  title: const Text('Tampilan subtitle lokal'),
                  subtitle: Text(
                    'Ukuran ${(_storage.getSubtitleScale() * 100).round()}% • jeda ${_storage.getSubtitleDelayMs()} ms',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (sheetContext) => StatefulBuilder(
                      builder: (context, setSheetState) => SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text('Tampilan Subtitle'),
                              ),
                              Slider(
                                value: _storage.getSubtitleScale(),
                                min: 0.8,
                                max: 1.8,
                                divisions: 10,
                                label:
                                    '${(_storage.getSubtitleScale() * 100).round()}%',
                                onChanged: (value) async {
                                  await _storage.setSubtitleScale(value);
                                  setSheetState(() {});
                                },
                              ),
                              Slider(
                                value: _storage.getSubtitleDelayMs().toDouble(),
                                min: -5000,
                                max: 5000,
                                divisions: 20,
                                label: '${_storage.getSubtitleDelayMs()} ms',
                                onChanged: (value) async {
                                  await _storage.setSubtitleDelayMs(
                                    value.round(),
                                  );
                                  setSheetState(() {});
                                },
                              ),
                              Slider(
                                value: _storage.getSubtitleBackgroundOpacity(),
                                min: 0,
                                max: 1,
                                divisions: 10,
                                label:
                                    'Latar ${(_storage.getSubtitleBackgroundOpacity() * 100).round()}%',
                                onChanged: (value) async {
                                  await _storage.setSubtitleBackgroundOpacity(
                                    value,
                                  );
                                  setSheetState(() {});
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            ExpansionTile(
              key: const PageStorageKey('settings-privacy'),
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Sesi & privasi'),
              subtitle: const Text('Pemulihan, PiP, dan notifikasi'),
              children: [
                SwitchListTile.adaptive(
                  secondary: const Icon(
                    Icons.restore_page_outlined,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Tawarkan pemulihan sesi terakhir'),
                  subtitle: const Text(
                    'Simpan halaman detail/player terakhir selama maksimal 7 hari.',
                  ),
                  value: _storage.getSessionRestoreEnabled(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: _storage.setSessionRestoreEnabled,
                ),
                SwitchListTile.adaptive(
                  secondary: const Icon(
                    Icons.privacy_tip_outlined,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Lindungi tampilan sensitif'),
                  subtitle: const Text(
                    'Blokir screenshot dan preview aplikasi pada recent apps Android.',
                  ),
                  value: _storage.getPrivacyShieldEnabled(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: (enabled) async {
                    await _storage.setPrivacyShieldEnabled(enabled);
                    await PictureInPictureService().setPrivacyShield(enabled);
                  },
                ),
                SwitchListTile.adaptive(
                  secondary: const Icon(
                    Icons.picture_in_picture_alt_rounded,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text(
                    'Picture-in-Picture otomatis',
                    style: TextStyle(color: AppTheme.ytTextPrimary),
                  ),
                  subtitle: const Text(
                    'Tampilkan mini player saat meninggalkan aplikasi dari layar tonton (Android 8+).',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.ytTextSecondary,
                    ),
                  ),
                  value: _storage.getPictureInPictureEnabled(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: (enabled) async {
                    final pip = PictureInPictureService();
                    if (enabled && !await pip.isSupported()) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Picture-in-Picture tidak didukung atau belum diizinkan perangkat ini.',
                          ),
                        ),
                      );
                      return;
                    }
                    await _storage.setPictureInPictureEnabled(enabled);
                    await pip.setEnabled(enabled);
                  },
                ),
                SwitchListTile.adaptive(
                  secondary: const Icon(
                    Icons.notification_important_outlined,
                    color: AppTheme.ytTextPrimary,
                  ),
                  title: const Text('Kontrol player di notifikasi'),
                  subtitle: const Text(
                    'Opt-in Android: Putar/Jeda/Berikutnya dari notification dan lock screen.',
                  ),
                  value: _storage.getMediaNotificationEnabled(),
                  activeTrackColor: AppTheme.ytRed,
                  onChanged: (enabled) async {
                    await _storage.setMediaNotificationEnabled(enabled);
                    if (!enabled) {
                      await PictureInPictureService().clearMediaPlayback();
                    }
                  },
                ),
              ],
            ),
            ListTile(
              leading: const Icon(
                Icons.monitor_heart_outlined,
                color: AppTheme.ytTextPrimary,
              ),
              title: const Text(
                'Status & Diagnostik',
                style: TextStyle(color: AppTheme.ytTextPrimary),
              ),
              subtitle: Text(
                '${_providerHealthLabel(_currentProvider)} • ${_apiService.cacheHits} cache hit sesi ini',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.ytTextSecondary,
                ),
              ),
              trailing: const Icon(Icons.copy_outlined),
              onTap: _copyDiagnostics,
            ),

            const Divider(height: 24),

            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Data lokal',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(
                Icons.backup_outlined,
                color: AppTheme.ytTextPrimary,
              ),
              title: const Text(
                'Cadangkan & Pulihkan',
                style: TextStyle(color: AppTheme.ytTextPrimary),
              ),
              subtitle: const Text(
                'Pindahkan koleksi dan progress menggunakan backup JSON.',
                style: TextStyle(fontSize: 12, color: AppTheme.ytTextSecondary),
              ),
              trailing: const Icon(
                Icons.chevron_right,
                color: AppTheme.ytTextSecondary,
              ),
              onTap: _showBackupSheet,
            ),

            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'AnimeTube • Pengaturan berlaku sesuai dukungan perangkat dan player.',
                style: TextStyle(color: AppTheme.ytTextSecondary),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Kredit Download Manager'),
              subtitle: const Text(
                'AB Download Manager · amir1376 & kontributor',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const DownloadCreditsScreen(),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.code),
              title: const Text('Lisensi open source'),
              subtitle: const Text(
                'Flutter Animations, Drift, media_kit, cache gambar, dan sticky header',
              ),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'AnimeTube',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
