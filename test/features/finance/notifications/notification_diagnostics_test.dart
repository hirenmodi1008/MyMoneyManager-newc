import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/features/finance/notifications/notification_diagnostics.dart';

void main() {
  group('NotificationDiagnostics', () {
    test('retains only the newest events within configured capacity', () {
      final diagnostics = NotificationDiagnostics(capacity: 2);
      diagnostics.record(
        operation: 'reconcile',
        outcome: 'started',
        occurredAt: DateTime.utc(2026, 12, 3),
      );
      diagnostics.record(
          operation: 'schedule', outcome: 'success', itemCount: 1);
      diagnostics.record(operation: 'cancel', outcome: 'failed', itemCount: 1);

      expect(diagnostics.events, hasLength(2));
      expect(diagnostics.events.first.operation, 'schedule');
      expect(diagnostics.events.last.outcome, 'failed');
    });

    test('rejects arbitrary operation and outcome strings', () {
      final diagnostics = NotificationDiagnostics();
      expect(
        () =>
            diagnostics.record(operation: 'profile-secret', outcome: 'success'),
        throwsArgumentError,
      );
      expect(
        () => diagnostics.record(
            operation: 'schedule', outcome: 'exception text'),
        throwsArgumentError,
      );
    });

    test('does not expose profile, rule, or notification identifier fields',
        () {
      final diagnostics = NotificationDiagnostics();
      diagnostics.record(
          operation: 'schedule', outcome: 'success', itemCount: 1);
      final event = diagnostics.events.single;
      expect(event.operation, 'schedule');
      expect(event.outcome, 'success');
      expect(event.itemCount, 1);
      expect(event.toString(), isNot(contains('profile_id')));
      expect(event.toString(), isNot(contains('rule_id')));
    });

    test('clear removes retained events', () {
      final diagnostics = NotificationDiagnostics();
      diagnostics.record(operation: 'reconcile', outcome: 'success');
      diagnostics.clear();
      expect(diagnostics.events, isEmpty);
    });
  });
}
