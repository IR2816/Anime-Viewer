import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Thin Android bridge for Picture-in-Picture.
///
/// The activity only enters PiP while at least one WatchScreen is active and
/// the user has enabled the local preference. Other platforms fail safely.
class PictureInPictureService {
  static final PictureInPictureService _instance =
      PictureInPictureService._internal();
  factory PictureInPictureService() => _instance;
  PictureInPictureService._internal() {
    _channel.setMethodCallHandler(_handlePlatformCall);
  }

  static const MethodChannel _channel = MethodChannel(
    'com.ir2816.animetube/picture_in_picture',
  );

  int _activePlayers = 0;
  bool _enabled = false;
  final _mediaActions = StreamController<String>.broadcast();

  bool get enabled => _enabled;
  Stream<String> get mediaActions => _mediaActions.stream;

  Future<dynamic> _handlePlatformCall(MethodCall call) async {
    if (call.method == 'mediaAction') {
      final action = call.arguments?.toString();
      if (action != null) _mediaActions.add(action);
    }
  }

  Future<bool> isSupported() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> configure(bool enabled) async {
    _enabled = enabled;
    await _sendState();
  }

  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
    await _sendState();
  }

  Future<void> registerPlayer() async {
    _activePlayers++;
    await _sendState();
  }

  Future<void> unregisterPlayer() async {
    if (_activePlayers > 0) _activePlayers--;
    await _sendPlaybackState();
  }

  Future<bool> enterNow() async {
    if (!_enabled || _activePlayers == 0) return false;
    try {
      return await _channel.invokeMethod<bool>('enter') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> setPrivacyShield(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setPrivacyShield', enabled);
    } on PlatformException {
      // Optional Android window protection.
    } on MissingPluginException {
      // Expected outside Android.
    }
  }

  Future<void> setScreenBrightness(double value) async {
    try {
      await _channel.invokeMethod<void>(
        'setScreenBrightness',
        value.clamp(0.05, 1.0),
      );
    } on PlatformException {
      // Brightness gesture is Android-only.
    } on MissingPluginException {
      // Expected outside Android.
    }
  }

  Future<void> setMediaPlayback({
    required String title,
    required bool playing,
  }) async {
    try {
      await _channel.invokeMethod<void>('setMediaPlayback', {
        'title': title,
        'playing': playing,
      });
    } on PlatformException {
      // Notification controls are optional and Android-only.
    } on MissingPluginException {
      // Expected outside Android.
    }
  }

  Future<void> clearMediaPlayback() async {
    try {
      await _channel.invokeMethod<void>('clearMediaPlayback');
    } on PlatformException {
      // Optional Android media notification.
    } on MissingPluginException {
      // Expected outside Android.
    }
  }

  Future<void> _sendState() async {
    try {
      await _channel.invokeMethod<void>('setEnabled', _enabled);
      await _sendPlaybackState();
    } on PlatformException {
      // PiP is optional; unsupported devices keep normal playback behavior.
    } on MissingPluginException {
      // Expected outside Android.
    }
  }

  Future<void> _sendPlaybackState() async {
    try {
      await _channel.invokeMethod<void>(
        'setPlaybackActive',
        _activePlayers > 0,
      );
    } on PlatformException {
      // Optional platform feature.
    } on MissingPluginException {
      // Expected outside Android.
    }
  }
}
