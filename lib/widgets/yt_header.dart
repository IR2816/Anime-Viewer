import 'package:flutter/material.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../screens/search_screen.dart';
import '../screens/downloads_screen.dart';
import 'provider_picker_sheet.dart';
import 'anime_glass_surface.dart';

class YtHeader extends StatelessWidget implements PreferredSizeWidget {
  final String currentProvider;
  final Function(String) onProviderChanged;

  const YtHeader({
    super.key,
    required this.currentProvider,
    required this.onProviderChanged,
  });

  @override
  Size get preferredSize => const Size.fromHeight(64);

  Future<void> _showProviderDialog(BuildContext context) async {
    final selected = await showProviderPicker(
      context,
      currentProvider: currentProvider,
    );
    if (selected == null || selected == currentProvider) return;
    onProviderChanged(selected);
    await StorageService().setSelectedProvider(selected);
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    final provider = AnimeProviders.byId(currentProvider);

    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      toolbarHeight: 64,
      titleSpacing: 16,
      flexibleSpace: const AnimeGlassSurface(
        borderRadius: BorderRadius.zero,
        color: AppTheme.glassChrome,
        blurSigma: 20,
        border: Border(
          bottom: BorderSide(color: AppTheme.glassBorder, width: 0.7),
        ),
        child: SizedBox.expand(),
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppTheme.ytRed,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.28),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.ytRed.withValues(alpha: 0.24),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: const Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 25,
                  ),
                ),
                Positioned(
                  right: -3,
                  top: -4,
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: AppTheme.brandCyan,
                    size: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AnimeTube',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    letterSpacing: -0.6,
                  ),
                ),
                Text(
                  'STORIES  •  WORLDS  •  ANIME',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppTheme.ytTextTertiary,
                    fontWeight: FontWeight.w700,
                    fontSize: 6.5,
                    letterSpacing: 0.9,
                  ),
                ),
              ],
            ),
          ),
          if (!isCompact) ...[
            const SizedBox(width: 8),
            Container(
              width: 5,
              height: 5,
              decoration: const BoxDecoration(
                color: AppTheme.brandCyan,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
      actions: [
        if (isCompact)
          IconButton(
            icon: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppTheme.ytSurfaceElevated,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: AppTheme.ytBorder),
              ),
              child: Text(
                provider.shortName.characters.take(2).toString(),
                style: const TextStyle(
                  color: AppTheme.ytRed,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            tooltip: 'Ganti provider',
            onPressed: () => _showProviderDialog(context),
          ),
        if (!isCompact)
          InkWell(
            onTap: () => _showProviderDialog(context),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: AppTheme.ytSurfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.ytBorder, width: 0.7),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.hub_outlined,
                    size: 15,
                    color: AppTheme.brandCyan,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    provider.name,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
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
        IconButton(
          icon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppTheme.ytSurfaceElevated,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.downloading_rounded,
              size: 21,
              color: AppTheme.ytRed,
            ),
          ),
          tooltip: 'Download Manager',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DownloadsScreen()),
            );
          },
        ),
        IconButton(
          icon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppTheme.ytSurfaceElevated,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.search_rounded,
              size: 21,
              color: AppTheme.ytTextPrimary,
            ),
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
        const SizedBox(width: 8),
      ],
    );
  }
}
