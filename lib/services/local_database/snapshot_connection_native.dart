import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

Future<QueryExecutor?> openSnapshotConnection() async {
  final directory = await getApplicationSupportDirectory();
  return NativeDatabase.createInBackground(
    File('${directory.path}/animetube_snapshots.sqlite'),
  );
}
