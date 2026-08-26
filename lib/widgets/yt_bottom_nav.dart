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
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.ytBackground,
        border: Border(
          top: BorderSide(color: AppTheme.ytBorder, width: 0.5),
        ),
      ),
      child: BottomNavigationBar(
        currentIndex: currentIndex,
        onTap: onTabSelected,
        backgroundColor: AppTheme.ytBackground,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppTheme.ytTextPrimary,
        unselectedItemColor: AppTheme.ytTextSecondary,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home_filled),
            label: 'Beranda',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.explore_outlined),
            activeIcon: Icon(Icons.explore),
            label: 'Eksplor',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.subscriptions_outlined),
            activeIcon: Icon(Icons.subscriptions),
            label: 'Koleksi',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.video_library_outlined),
            activeIcon: Icon(Icons.video_library),
            label: 'Anda',
          ),
        ],
      ),
    );
  }
}
