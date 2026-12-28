import 'package:flutter/foundation.dart';
import 'package:video_player_media_kit/video_player_media_kit.dart';

/// Select once at process startup: never swap a backend underneath a controller.
class PlayerBackendService {
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool mediaKitActive = false;

  static void initialize(bool enabled) {
    if (!enabled || !supported || mediaKitActive) return;
    VideoPlayerMediaKit.ensureInitialized(android: true);
    mediaKitActive = true;
  }
}
