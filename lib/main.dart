import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme/app_theme.dart';
import 'services/storage_service.dart';
import 'services/anime_api_service.dart';
import 'screens/main_navigation_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Local Storage
  await StorageService().init();
  try {
    await AnimeApiService().initializeDownloads();
  } catch (_) {
    // Flutter Web tetap dapat berjalan; background download khusus aplikasi.
  }

  // Configure Status Bar & Navigation Bar for YouTube Dark Mode
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.ytBackground,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(const AnimeTubeApp());
}

class AnimeTubeApp extends StatelessWidget {
  const AnimeTubeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AnimeTube',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: const MainNavigationScreen(),
    );
  }
}
