import 'dart:async';
import 'dart:collection';

/// FIFO transport slots. Identical requests are coalesced by AnimeApiService.
class ApiRequestQueue {
  final int concurrency;
  final _waiting = Queue<Completer<void>>();
  int _active = 0;
  ApiRequestQueue({this.concurrency = 2}) : assert(concurrency > 0);

  Future<T> run<T>(Future<T> Function() operation) async {
    if (_active >= concurrency) {
      final ready = Completer<void>();
      _waiting.add(ready);
      await ready.future;
    } else {
      _active++;
    }
    try {
      return await operation();
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeFirst().complete();
      } else {
        _active--;
      }
    }
  }
}
