import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../screens/search_screen.dart';

class YtHeader extends StatelessWidget implements PreferredSizeWidget {
  final String currentProvider;
  final Function(String) onProviderChanged;

  const YtHeader({
    super.key,
    required this.currentProvider,
    required this.onProviderChanged,
  });

  @override
  Size get preferredSize => const Size.fromHeight(56);

  void _showProviderDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.ytSurfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Text(
                    'Pilih Sumber Anime (Provider)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.ytTextPrimary,
                    ),
                  ),
                ),
                const Divider(),
                _buildProviderTile(
                  ctx,
                  'otakudesu',
                  'Otakudesu',
                  'Lengkap dengan server sub-indo & rilis terbaru',
                  Icons.play_circle_fill,
                ),
                _buildProviderTile(
                  ctx,
                  'samehadaku',
                  'Samehadaku',
                  'Update cepat, Top 10 mingguan, & Anime Movies',
                  Icons.local_fire_department,
                ),
                _buildProviderTile(
                  ctx,
                  'donghua',
                  'Donghua Hub',
                  'Spesialis Anime China (3D Donghua)',
                  Icons.auto_awesome,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildProviderTile(
    BuildContext context,
    String value,
    String name,
    String subtitle,
    IconData icon,
  ) {
    final isSelected = currentProvider.toLowerCase() == value.toLowerCase();
    return ListTile(
      leading: Icon(
        icon,
        color: isSelected ? AppTheme.ytRed : AppTheme.ytTextSecondary,
      ),
      title: Text(
        name,
        style: TextStyle(
          color: isSelected ? AppTheme.ytRed : AppTheme.ytTextPrimary,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 12, color: AppTheme.ytTextTertiary),
      ),
      trailing: isSelected
          ? const Icon(Icons.check_circle, color: AppTheme.ytRed)
          : null,
      onTap: () {
        Navigator.pop(context);
        onProviderChanged(value);
        StorageService().setSelectedProvider(value);
      },
    );
  }

  void _showNotificationsDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.ytSurfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Container(
            height: 350,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Notifikasi Terbaru',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ytTextPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        color: AppTheme.ytTextSecondary,
                      ),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: ListView(
                    children: const [
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppTheme.ytRed,
                          child: Icon(
                            Icons.bolt,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          'Episode Baru Dirilis!',
                          style: TextStyle(
                            color: AppTheme.ytTextPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Anime favorit di Otakudesu & Samehadaku baru saja diupdate.',
                          style: TextStyle(
                            color: AppTheme.ytTextSecondary,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Text(
                          'Baru saja',
                          style: TextStyle(
                            color: AppTheme.ytTextTertiary,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppTheme.ytChipBackground,
                          child: Icon(
                            Icons.shield,
                            color: Colors.greenAccent,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          'API Rate Limit Safe',
                          style: TextStyle(
                            color: AppTheme.ytTextPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Smart cache aktif (50 req/menit terjaga aman).',
                          style: TextStyle(
                            color: AppTheme.ytTextSecondary,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Text(
                          'Aktif',
                          style: TextStyle(
                            color: AppTheme.ytTextTertiary,
                            fontSize: 10,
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
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 420;

    return AppBar(
      backgroundColor: AppTheme.ytBackground,
      elevation: 0,
      titleSpacing: 14,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // YouTube Style Red Play Logo
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.ytRed,
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(Icons.play_arrow, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 8),
          const Text(
            'AnimeTube',
            style: TextStyle(
              color: AppTheme.ytTextPrimary,
              fontWeight: FontWeight.w900,
              fontSize: 19,
              letterSpacing: -0.5,
            ),
          ),
          if (!isCompact) const SizedBox(width: 4),
          if (!isCompact)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
              decoration: BoxDecoration(
                color: AppTheme.ytSurfaceElevated,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppTheme.ytBorder, width: 0.5),
              ),
              child: Text(
                currentProvider.toUpperCase().substring(
                  0,
                  currentProvider.length > 4 ? 4 : currentProvider.length,
                ),
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ytRed,
                ),
              ),
            ),
        ],
      ),
      actions: [
        // Provider switcher pill button
        if (isCompact)
          IconButton(
            icon: const Icon(
              Icons.tune,
              size: 22,
              color: AppTheme.ytTextPrimary,
            ),
            tooltip: 'Ganti provider',
            onPressed: () => _showProviderDialog(context),
          ),
        if (!isCompact)
          InkWell(
            onTap: () => _showProviderDialog(context),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                color: AppTheme.ytSurfaceElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.ytBorder, width: 0.5),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.tune,
                    size: 14,
                    color: AppTheme.ytTextSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    currentProvider[0].toUpperCase() +
                        currentProvider.substring(1),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ytTextPrimary,
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 16,
                    color: AppTheme.ytTextSecondary,
                  ),
                ],
              ),
            ),
          ),
        // Cast icon
        if (!isCompact)
          IconButton(
            icon: const Icon(
              Icons.cast,
              size: 22,
              color: AppTheme.ytTextPrimary,
            ),
            tooltip: 'Cast',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Mencari perangkat streaming layar terdekat...',
                  ),
                  duration: Duration(seconds: 2),
                ),
              );
            },
          ),
        // Notifications icon
        IconButton(
          icon: const Icon(
            Icons.notifications_none_outlined,
            size: 24,
            color: AppTheme.ytTextPrimary,
          ),
          tooltip: 'Notifikasi',
          onPressed: () => _showNotificationsDialog(context),
        ),
        // Search icon
        IconButton(
          icon: const Icon(
            Icons.search,
            size: 24,
            color: AppTheme.ytTextPrimary,
          ),
          tooltip: 'Cari Anime',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    SearchScreen(initialProvider: currentProvider),
              ),
            );
          },
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}
