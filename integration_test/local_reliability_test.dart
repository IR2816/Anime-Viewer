import 'package:anime_viewer/services/picture_in_picture_service.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('preferensi reliability bertahan melalui plugin Android', (
    tester,
  ) async {
    final storage = StorageService();
    await storage.init();

    await storage.setDataSaverEnabled(true);
    await storage.setDownloadConcurrency(1);
    await storage.setMinimumFreeSpaceMb(512);
    await storage.setSessionRestoreEnabled(true);
    await storage.saveLastContentRoute({
      'type': 'watch',
      'episodeId': 'integration-episode',
      'animeId': 'integration-series',
      'title': 'Integration Test',
      'poster': '',
      'provider': 'otakudesu',
    });

    expect(
      storage.getStorageSchemaVersion(),
      StorageService.currentSchemaVersion,
    );
    expect(storage.getDataSaverEnabled(), isTrue);
    expect(storage.getDownloadConcurrency(), 1);
    expect(storage.getLastContentRoute()?['episodeId'], 'integration-episode');

    // Native bridge must fail safely even when PiP is unavailable on the device.
    await PictureInPictureService().configure(false);
    await PictureInPictureService().setPrivacyShield(false);

    await storage.clearLastContentRoute();
    await storage.setDataSaverEnabled(false);
    await storage.setDownloadConcurrency(2);
  });
}
