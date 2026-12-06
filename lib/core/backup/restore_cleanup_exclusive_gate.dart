import 'dart:async';

/// Serializes destructive restore-cleanup operations inside this Dart process.
///
/// This is an in-process guard only. The application must additionally hold
/// its profile-wide maintenance lock and stop database/receipt writers across
/// every isolate and native worker before invoking cleanup.
class RestoreCleanupExclusiveGate {
  Future<void> _tail = Future<void>.value();
  bool _held = false;

  bool get isHeld => _held;

  Future<T> run<T>(Future<T> Function() action) async {
    final previous = _tail;
    final release = Completer<void>();
    _tail = release.future;

    await previous;
    _held = true;
    try {
      return await action();
    } finally {
      _held = false;
      release.complete();
    }
  }
}
