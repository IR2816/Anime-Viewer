import 'dart:io';
import 'package:anime_viewer/services/local_database/snapshot_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Drift import preserves provider identity and cleared entries stay cleared after restart',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'animetube-snapshot-test-',
      );
      final file = File('${directory.path}/cache.sqlite');
      final legacy = <String, dynamic>{
        'otakudesu::same': {
          'data': {'title': 'A'},
        },
        'samehadaku::same': {
          'data': {'title': 'B'},
        },
      };
      var db = SnapshotDatabase(NativeDatabase(file));
      try {
        await db.importLegacyOnce(legacy);
        expect(await db.readSnapshots(), legacy);
        await db.replaceSnapshots({});
        await db.close();
        db = SnapshotDatabase(NativeDatabase(file));
        await db.importLegacyOnce(legacy);
        expect(await db.readSnapshots(), isEmpty);
      } finally {
        await db.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'Drift failed transaction preserves previous snapshots and caps cache at 30',
    () async {
      final db = SnapshotDatabase(NativeDatabase.memory());
      try {
        await db.importLegacyOnce({
          'otakudesu::a': {'data': 'saved'},
        });
        await expectLater(
          db.replaceSnapshots({
            'invalid': {'bad': Object()},
          }),
          throwsA(isA<Object>()),
        );
        expect((await db.readSnapshots()).keys, ['otakudesu::a']);
        await db.replaceSnapshots({
          for (var i = 0; i < 40; i++) 'otakudesu::$i': {'data': i},
        });
        expect((await db.readSnapshots()).length, 30);
      } finally {
        await db.close();
      }
    },
  );
}
