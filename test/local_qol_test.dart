import 'dart:convert';
import 'package:anime_viewer/models/anime_model.dart';
import 'package:anime_viewer/models/collection_status.dart';
import 'package:anime_viewer/screens/local_library_screen.dart';
import 'package:anime_viewer/screens/settings_screen.dart';
import 'package:anime_viewer/screens/storage_center_screen.dart';
import 'package:anime_viewer/services/storage_service.dart';
import 'package:anime_viewer/services/anime_api_service.dart';
import 'package:anime_viewer/utils/local_diagnostics.dart';
import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = StorageService();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await storage.init();
  });
  test('Status koleksi terpisah per provider dan ikut backup', () async {
    await storage.setSeriesStatus('otakudesu', 'same', CollectionStatus.paused);
    await storage.setSeriesStatus(
      'samehadaku',
      'same',
      CollectionStatus.completed,
    );
    final backup = await storage.exportBackup();
    await storage.setSeriesStatus('otakudesu', 'same', null);
    await storage.importBackup(backup);
    expect(
      storage.getSeriesStatus('otakudesu', 'same'),
      CollectionStatus.paused,
    );
    expect(
      storage.getSeriesStatus('samehadaku', 'same'),
      CollectionStatus.completed,
    );
    expect(storage.getHistory(), isEmpty);
    final decoded = json.decode(backup) as Map;
    decoded['data']['seriesStatuses'] = {
      'unknown::id': 'watching',
      'otakudesu::x': 'wrong',
    };
    await storage.importBackup(json.encode(decoded));
    expect(storage.getSeriesStatuses(), isEmpty);
  });
  test('Pengingat backup bukan sekadar ekspor, dapat ditunda', () async {
    await storage.markBackupSaved(storage.backupCollectionFingerprint());
    for (var i = 0; i < 10; i++) {
      await storage.setSeriesStatus(
        'otakudesu',
        'new$i',
        CollectionStatus.watching,
      );
    }
    expect(storage.shouldRemindBackup, isTrue);
    await storage.exportBackup();
    expect(storage.shouldRemindBackup, isTrue);
    await storage.markBackupSaved(storage.backupCollectionFingerprint());
    expect(storage.shouldRemindBackup, isFalse);
    for (var i = 10; i < 20; i++) {
      await storage.setSeriesStatus(
        'otakudesu',
        'new$i',
        CollectionStatus.paused,
      );
    }
    await storage.snoozeBackupReminder();
    expect(storage.shouldRemindBackup, isFalse);
  });
  test('Laporan hanya menerima kategori/provider yang dikenal', () {
    final report = localDiagnosticReport(
      provider: 'https://bad/?token=secret',
      category: 'secret',
      requests: 999,
      cacheEntries: -5,
      failures: 2,
    );
    expect(report, contains(appReleaseVersion));
    expect(report, contains('45/45'));
    expect(report, isNot(contains('secret')));
    expect(report, isNot(contains('https://')));
  });
  testWidgets(
    'Cari setelan menampilkan kontrol yang dapat digunakan tanpa API',
    (tester) async {
      var requests = 0;
      AnimeApiService().httpClientForTesting = MockClient((_) async {
        requests++;
        throw StateError('Tidak boleh request');
      });
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            currentProvider: 'otakudesu',
            onProviderChanged: (_) {},
          ),
        ),
      );
      await tester.enterText(find.byType(TextField).first, 'autoplay');
      await tester.pumpAndSettle();
      final before = storage.getAutoplayNext();
      await tester.tap(find.text('Autoplay episode berikutnya'));
      await tester.pumpAndSettle();
      expect(storage.getAutoplayNext(), !before);
      await tester.enterText(find.byType(TextField).first, 'tak ditemukan xyz');
      await tester.pumpAndSettle();
      expect(find.textContaining('Setelan tidak ditemukan'), findsOneWidget);
      expect(requests, 0);
    },
  );
  testWidgets('Detail offline tidak menjalankan request katalog atau gambar', (
    tester,
  ) async {
    var requests = 0;
    AnimeApiService().httpClientForTesting = MockClient((_) async {
      requests++;
      throw StateError('Tidak boleh request');
    });
    await storage.toggleSubscription(
      AnimeItem(
        title: 'Seri offline',
        poster: 'https://example.com/image.jpg',
        animeId: 'offline',
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: LocalLibraryScreen()));
    await tester.tap(find.text('Seri offline'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Detail belum pernah disimpan'), findsOneWidget);
    expect(requests, 0);
    expect(find.byType(Image), findsNothing);
  });
  testWidgets(
    'Pusat penyimpanan muat di layar pendek dan hapus cache bisa dibatalkan',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await storage.saveDetailSnapshot(
        AnimeDetail.fromJson({
          'title': 'Snapshot',
          'episodeList': [],
        }, 'snapshot-test'),
      );
      final before = storage.snapshotBytes;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: StorageCenterScreen(loadRecords: () async => []),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bersihkan cache'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bersihkan cache'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(storage.snapshotBytes, before);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Penyimpanan urut terbesar, batal aman, gagal hapus dipertahankan',
    (tester) async {
      final records = [
        TaskRecord(
          DownloadTask(url: 'https://example.com/s.mp4', displayName: 'Kecil'),
          TaskStatus.complete,
          1,
          10,
        ),
        TaskRecord(
          DownloadTask(url: 'https://example.com/b.mp4', displayName: 'Besar'),
          TaskStatus.complete,
          1,
          100,
        ),
      ];
      var deleted = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StorageCenterScreen(
            loadRecords: () async => List.of(records),
            deleteFile: (task) async {
              deleted++;
              if (task.displayName == 'Kecil') return false;
              records.removeWhere((r) => r.taskId == task.taskId);
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Besar')).dy,
        lessThan(tester.getTopLeft(find.text('Kecil')).dy),
      );
      await tester.tap(find.text('Besar'));
      await tester.tap(find.text('Kecil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus pilihan (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(deleted, 0);
      await tester.tap(find.text('Hapus pilihan (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
      expect(deleted, 2);
      expect(records.single.task.displayName, 'Kecil');
      expect(find.text('Hapus pilihan (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
