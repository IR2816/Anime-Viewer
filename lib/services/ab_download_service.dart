import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:background_downloader/background_downloader.dart';

/// Android AB engine bridge. Legacy package types are a compatibility DTO only.
/// Catalog access and public-path persistence remain in AnimeApiService/StorageService.
class AbDownloadService {
  static const channel = MethodChannel('animetube/ab_downloads');
  static const events = EventChannel('animetube/ab_download_events');
  final _updates = StreamController<TaskUpdate>.broadcast();
  final Map<String, TaskStatus> _statuses = {};
  StreamSubscription<dynamic>? _subscription;
  Stream<TaskUpdate> get updates => _updates.stream;
  static bool owns(Task task) => task.taskId.startsWith('ab_');

  Future<void> initialize() async {
    _subscription ??= events.receiveBroadcastStream().listen(
      (dynamic value) => _decode(value as List, emit: true),
      onError: (Object error) => _updates.addError(error),
    );
    await records();
  }

  List<TaskRecord> _decode(List rows, {bool emit = false}) {
    return rows.map((dynamic raw) {
      final row = Map<String, dynamic>.from(raw as Map);
      final task = DownloadTask.fromJson(
        Map<String, dynamic>.from(jsonDecode(row['taskJson'] as String) as Map),
      );
      final status = TaskStatus.values.firstWhere(
        (value) => value.name == row['status'],
        orElse: () => TaskStatus.failed,
      );
      final total = (row['total'] as num?)?.toInt() ?? -1;
      final bytes = (row['bytes'] as num?)?.toInt() ?? 0;
      final progress = status == TaskStatus.complete
          ? 1.0
          : total > 0
          ? (bytes / total).clamp(0.0, 1.0)
          : 0.0;
      final speed = (row['speed'] as num?)?.toDouble() ?? 0;
      if (emit &&
          (status == TaskStatus.running || _statuses[task.taskId] != status)) {
        if (_statuses[task.taskId] != status) {
          _updates.add(TaskStatusUpdate(task, status));
        }
        _updates.add(
          TaskProgressUpdate(
            task,
            progress,
            total,
            speed / 1000000,
            speed > 0 && total > bytes
                ? Duration(seconds: ((total - bytes) / speed).ceil())
                : const Duration(seconds: -1),
          ),
        );
      }
      if (emit) _statuses[task.taskId] = status;
      return TaskRecord(task, status, progress, total);
    }).toList();
  }

  Future<List<TaskRecord>> records() async =>
      _decode(await channel.invokeListMethod<dynamic>('records') ?? []);

  Future<void> configure(int concurrency, int minimumFreeMb, int retries) =>
      channel.invokeMethod<void>('configure', {
        'concurrency': concurrency,
        'minimumFreeMb': minimumFreeMb,
        'retries': retries,
      });

  Future<bool> enqueue(DownloadTask task) async =>
      await channel.invokeMethod<bool>('enqueue', {
        'taskJson': jsonEncode(task.toJson()),
        'filePath': await task.filePath(),
      }) ??
      false;

  Future<bool> action(String action, String taskId) async {
    final result =
        await channel.invokeMethod<bool>(action, {'taskId': taskId}) ?? false;
    if (result) {
      _decode(
        await channel.invokeListMethod<dynamic>('records') ?? [],
        emit: true,
      );
    }
    return result;
  }
}
