import 'dart:ui';

import 'package:flutter/material.dart';
import '../models/anime_provider.dart';
import '../theme/app_theme.dart';
import '../services/storage_service.dart';
import '../screens/search_screen.dart';
import '../screens/downloads_screen.dart';
import 'provider_picker_sheet.dart';

class YtHeader extends StatelessWidget implements PreferredSizeWidget {
  final String currentProvider;
  final Function(String) onProviderChanged;
  const YtHeader({
    super.key,
    required this.currentProvider,
    required this.onProviderChanged,
  });

  @override
  Size get preferredSize => const Size.fromHeight(80);

  Future<void> _showProviderDialog(BuildContext context) async {
    final selected = await showProviderPicker(
      context,
      currentProvider: currentProvider,
    );
    if (!context.mounted || selected == null || selected == currentProvider) {
      return;
    }
    onProviderChanged(selected);
    await StorageService().setSelectedProvider(selected);
  }

  @override
  Widget build(BuildContext context) {
    final provider = AnimeProviders.byId(currentProvider);
    final compact = MediaQuery.sizeOf(context).width < 360;
    final noBlur =
        MediaQuery.disableAnimationsOf(context) ||
        StorageService().getHighContrastEnabled();
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: noBlur ? 0 : 14,
          sigmaY: noBlur ? 0 : 14,
        ),
        child: Container(
          height: 80 + MediaQuery.of(context).padding.top,
          decoration: BoxDecoration(
            color: AppTheme.ytBackground.withValues(alpha: noBlur ? 1 : 0.88),
            border: const Border(
              bottom: BorderSide(color: AppTheme.ytBorder, width: 0.5),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 80,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(width: 14),
                  // Logo & provider selector
                  Expanded(
                    child: Tooltip(
                      message: 'Ganti provider',
                      child: Semantics(
                        button: true,
                        label: 'Ganti provider, sumber aktif ${provider.name}',
                        child: InkWell(
                          onTap: () => _showProviderDialog(context),
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                if (!compact) ...[
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: AppTheme.ytRed,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Icon(
                                      Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 26,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'AnimeTube',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.8,
                                          color: AppTheme.ytTextPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.ytRed.withValues(
                                            alpha: 0.14,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          border: Border.all(
                                            color: AppTheme.ytRed.withValues(
                                              alpha: 0.3,
                                            ),
                                            width: 0.6,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 5,
                                              height: 5,
                                              decoration: const BoxDecoration(
                                                color: AppTheme.success,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                provider.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppTheme.ytTextPrimary,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 2),
                                            const Icon(
                                              Icons.keyboard_arrow_down_rounded,
                                              size: 13,
                                              color: AppTheme.ytRed,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Action icons
                  IconButton(
                    tooltip: 'Download Manager',
                    icon: const Icon(Icons.download_outlined, size: 22),
                    color: AppTheme.ytTextSecondary,
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DownloadsScreen(),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Material(
                      color: AppTheme.ytSurfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        customBorder: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                SearchScreen(initialProvider: currentProvider),
                          ),
                        ),
                        child: const Tooltip(
                          message: 'Cari Anime',
                          child: Padding(
                            padding: EdgeInsets.all(13),
                            child: Icon(
                              Icons.search_rounded,
                              size: 22,
                              color: AppTheme.ytTextPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
