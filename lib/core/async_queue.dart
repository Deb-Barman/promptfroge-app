import 'dart:async';

/// Runs async operations strictly one after another, in the order they were requested.
///
/// The vault uses it so a save, a favourite toggle and a bulk edit can never read the same prompt at the same moment
/// and overwrite each other's change. An operation that throws reports the error to its own caller only; the queue
/// keeps going.
class AsyncQueue {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() op) {
    final done = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        done.complete(await op());
      } catch (e, st) {
        done.completeError(e, st);
      }
    });
    return done.future;
  }
}
