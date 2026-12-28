import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme/app_theme.dart';
import 'services/storage_service.dart';
import 'services/anime_api_service.dart';
import 'services/picture_in_picture_service.dart';
import 'services/player_backend_service.dart';
import 'screens/main_navigation_screen.dart';

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      FlutterError.onError = (details) {
        FlutterError.presentError(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'AnimeTube runtime',
          ),
        );
        return true;
      };
      ErrorWidget.builder = (_) => const _FriendlyErrorWidget();

      // Initialize Local Storage
      await StorageService().init();
      await StorageService().initializeSnapshotDatabase();
      try {
        PlayerBackendService.initialize(StorageService().getMediaKitEnabled());
      } catch (_) {
        // Keep the registered platform player if optional native loading fails.
      }
      await PictureInPictureService().configure(
        StorageService().getPictureInPictureEnabled(),
      );
      await PictureInPictureService().setPrivacyShield(
        StorageService().getPrivacyShieldEnabled(),
      );
      try {
        await AnimeApiService().initializeDownloads();
      } catch (_) {
        // Aplikasi tetap dapat berjalan jika downloader tidak tersedia.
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
    },
    (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'AnimeTube zone',
        ),
      );
    },
  );
}

class _FriendlyErrorWidget extends StatelessWidget {
  const _FriendlyErrorWidget();

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: AppTheme.ytBackground,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, color: AppTheme.ytRed, size: 42),
                SizedBox(height: 12),
                Text(
                  'Bagian ini gagal ditampilkan',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.ytTextPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Kembali ke halaman sebelumnya lalu coba lagi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.ytTextSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AnimeTubeApp extends StatelessWidget {
  const AnimeTubeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StorageService(),
      builder: (context, _) {
        final storage = StorageService();
        final imageCache = PaintingBinding.instance.imageCache;
        imageCache.maximumSize = storage.getDataSaverEnabled() ? 80 : 200;
        imageCache.maximumSizeBytes = storage.getDataSaverEnabled()
            ? 40 << 20
            : 100 << 20;
        return MaterialApp(
          title: 'AnimeTube',
          restorationScopeId: 'animetube_app',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.buildDarkTheme(
            highContrast: storage.getHighContrastEnabled(),
            largeTouchTargets: storage.getLargeTouchTargetsEnabled(),
          ),
          darkTheme: AppTheme.buildDarkTheme(
            highContrast: storage.getHighContrastEnabled(),
            largeTouchTargets: storage.getLargeTouchTargetsEnabled(),
          ),
          themeMode: ThemeMode.dark,
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                textScaler: TextScaler.linear(storage.getTextScale()),
                disableAnimations: storage.getReduceMotionEnabled(),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const MainNavigationScreen(),
        );
      },
    );
  }
}
