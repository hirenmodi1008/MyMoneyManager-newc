/// Privacy-safe, bounded diagnostics for local notification operations.
///
/// Events intentionally exclude profile IDs, notification IDs, rule IDs,
/// payloads, titles, bodies, and exception messages.
class NotificationDiagnosticEvent {
  const NotificationDiagnosticEvent({
    required this.occurredAt,
    required this.operation,
    required this.outcome,
    required this.itemCount,
  });

  final DateTime occurredAt;
  final String operation;
  final String outcome;
  final int itemCount;
}

class NotificationDiagnostics {
  NotificationDiagnostics({this.capacity = 100}) {
    if (capacity < 1 || capacity > 1000) {
      throw ArgumentError.value(
          capacity, 'capacity', 'Must be between 1 and 1000.');
    }
  }

  final int capacity;
  final List<NotificationDiagnosticEvent> _events = [];

  List<NotificationDiagnosticEvent> get events => List.unmodifiable(_events);

  void record({
    required String operation,
    required String outcome,
    int itemCount = 0,
    DateTime? occurredAt,
  }) {
    if (!_allowedOperations.contains(operation)) {
      throw ArgumentError.value(
          operation, 'operation', 'Unsupported diagnostic operation.');
    }
    if (!_allowedOutcomes.contains(outcome)) {
      throw ArgumentError.value(
          outcome, 'outcome', 'Unsupported diagnostic outcome.');
    }
    if (itemCount < 0) {
      throw ArgumentError.value(
          itemCount, 'itemCount', 'Must not be negative.');
    }

    _events.add(NotificationDiagnosticEvent(
      occurredAt: (occurredAt ?? DateTime.now()).toUtc(),
      operation: operation,
      outcome: outcome,
      itemCount: itemCount,
    ));
    if (_events.length > capacity) {
      _events.removeRange(0, _events.length - capacity);
    }
  }

  void clear() => _events.clear();

  static const _allowedOperations = {
    'reconcile',
    'permission_check',
    'schedule',
    'cancel',
    'verify',
    'journal',
  };

  static const _allowedOutcomes = {
    'started',
    'success',
    'denied',
    'failed',
    'skipped',
  };
}
