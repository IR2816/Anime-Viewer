import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android document-picker bridge for portable AnimeTube backup files.
///
/// Clipboard backup remains available on every platform. This bridge never
/// sends backup content to a server and only reads/writes after user selection.
class BackupFileService {
  static const _channel = MethodChannel('com.ir2816.animetube/backup_file');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> exportBackup(String contents) async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('exportBackup', {
            'contents': contents,
            'filename':
                'AnimeTube_Backup_${DateTime.now().toIso8601String().substring(0, 10)}.animetube-backup',
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<String?> importBackup() async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('importBackup');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
