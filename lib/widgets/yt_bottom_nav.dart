import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.ytSurface.withValues(alpha: 0.96),
        border: const Border(
          top: BorderSide(color: AppTheme.ytBorder, width: 0.7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, -5),
          ),
        ],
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
