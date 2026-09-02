import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'anime_glass_surface.dart';

class YtBottomNav extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTabSelected;

  const YtBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    return AnimeGlassSurface(
      borderRadius: BorderRadius.zero,
      color: AppTheme.glassChrome,
      blurSigma: 20,
      border: const Border(
        top: BorderSide(color: AppTheme.ytBorder, width: 0.7),
      ),
      child: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: onTabSelected,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_rounded),
            label: 'Eksplor',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmarks_rounded),
            label: 'Koleksi',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_rounded),
            label: 'Anda',
          ),
        ],
      ),
    );
  }
}
