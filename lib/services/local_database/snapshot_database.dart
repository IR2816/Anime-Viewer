import 'dart:convert';

import 'package:drift/drift.dart';

/// Small first-stage database migration: bounded, provider-qualified snapshots.
/// Only StorageService owns this database. No UI or networking belongs here.
class SnapshotDatabase extends GeneratedDatabase {
  SnapshotDatabase(super.executor);

  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement(
        'CREATE TABLE snapshots (identity TEXT PRIMARY KEY, payload TEXT NOT NULL)',
      );
      await customStatement(
        'CREATE TABLE metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
    },
  );

  Future<void> importLegacyOnce(Map<String, dynamic> snapshots) =>
      transaction(() async {
        final imported = await customSelect(
          "SELECT value FROM metadata WHERE key = 'legacy_imported'",
        ).get();
        if (imported.isNotEmpty) return;
        await _replace(snapshots);
        await customStatement(
          "INSERT INTO metadata VALUES ('legacy_imported', '1')",
        );
      });

  Future<Map<String, dynamic>> readSnapshots() async {
    final rows = await customSelect(
      'SELECT identity, payload FROM snapshots ORDER BY rowid',
    ).get();
    final result = <String, dynamic>{};
    for (final row in rows) {
      try {
        final payload = jsonDecode(row.read<String>('payload'));
        if (payload is Map<String, dynamic>) {
          result[row.read<String>('identity')] = payload;
        }
      } catch (_) {
        // A malformed cache entry must not prevent reading other snapshots.
      }
    }
    return result;
  }

  Future<void> replaceSnapshots(Map<String, dynamic> snapshots) =>
      transaction(() => _replace(snapshots));

  Future<void> _replace(Map<String, dynamic> snapshots) async {
    // Encode before deleting: invalid values cannot erase the previous cache.
    final rows = snapshots.entries
        .where((e) => e.value is Map)
        .take(30)
        .map((e) => (e.key, jsonEncode(e.value)))
        .toList();
    await customStatement('DELETE FROM snapshots');
    for (final row in rows) {
      await customStatement(
        'INSERT INTO snapshots(identity, payload) VALUES (?, ?)',
        [row.$1, row.$2],
      );
    }
  }
}
