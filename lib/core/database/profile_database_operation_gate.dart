import 'dart:async';

/// Prevents new database work once close begins and lets existing operations
/// finish before the native connection is closed.
class ProfileDatabaseOperationGate {
  int _activeOperations = 0;
  bool _closing = false;
  bool _closed = false;
  Completer<void>? _drained;
  Future<void>? _closeOperation;

  bool get isClosing => _closing;
  bool get isClosed => _closed;
  int get activeOperations => _activeOperations;

  Future<T> run<T>(Future<T> Function() operation) async {
    if (_closing || _closed) {
      throw StateError('Profile database is closing or already closed.');
    }
    _activeOperations++;
    try {
      return await operation();
    } finally {
      _activeOperations--;
      if (_activeOperations == 0 &&
          _drained != null &&
          !_drained!.isCompleted) {
        _drained!.complete();
      }
    }
  }

  Future<void> close(Future<void> Function() closeNative) {
    final existing = _closeOperation;
    if (existing != null) return existing;
    if (_closed) return Future<void>.value();

    _closing = true;
    late final Future<void> tracked;
    tracked = _closeAfterDrain(closeNative).whenComplete(() {
      if (identical(_closeOperation, tracked)) _closeOperation = null;
    });
    _closeOperation = tracked;
    return tracked;
  }

  Future<void> _closeAfterDrain(Future<void> Function() closeNative) async {
    if (_activeOperations > 0) {
      _drained ??= Completer<void>();
      await _drained!.future;
    }
    await closeNative();
    _closed = true;
  }
}
