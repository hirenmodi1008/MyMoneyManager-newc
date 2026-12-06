import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/features/finance/domain/recurring_calendar.dart';

void main() {
  group('RecurringCalendar', () {
    test('daily recurrence preserves UTC mode and complete clock precision',
        () {
      final due = DateTime.utc(2026, 12, 5, 23, 58, 41, 234, 567);
      final next = RecurringCalendar.nextOccurrence(due, 'daily');

      expect(next.isUtc, isTrue);
      expect(next, DateTime.utc(2026, 12, 6, 23, 58, 41, 234, 567));
    });

    test('weekly recurrence advances seven calendar days in UTC', () {
      final due = DateTime.utc(2026, 12, 30, 8, 15, 12, 345, 678);
      final next = RecurringCalendar.nextOccurrence(due, 'weekly');

      expect(next.isUtc, isTrue);
      expect(next, DateTime.utc(2027, 1, 6, 8, 15, 12, 345, 678));
    });

    test('monthly recurrence clamps month end and preserves UTC clock', () {
      final due = DateTime.utc(2026, 1, 31, 7, 8, 9, 10, 11);
      final next = RecurringCalendar.nextOccurrence(due, 'monthly');

      expect(next.isUtc, isTrue);
      expect(next, DateTime.utc(2026, 2, 28, 7, 8, 9, 10, 11));
    });

    test('yearly recurrence clamps leap day in a non-leap year', () {
      final due = DateTime.utc(2024, 2, 29, 12, 30, 5, 6, 7);
      final next = RecurringCalendar.nextOccurrence(due, 'yearly');

      expect(next.isUtc, isTrue);
      expect(next, DateTime.utc(2025, 2, 28, 12, 30, 5, 6, 7));
    });

    test('yearly recurrence preserves the clamped day on the next advance', () {
      final due = DateTime.utc(2024, 2, 29, 12, 30);
      final next = RecurringCalendar.nextOccurrence(due, 'yearly');
      final following = RecurringCalendar.nextOccurrence(next, 'yearly');

      expect(following, DateTime.utc(2026, 2, 28, 12, 30));
    });

    test('local DateTime input remains local', () {
      final due = DateTime(2026, 5, 12, 9, 20, 30, 40, 50);
      final next = RecurringCalendar.nextOccurrence(due, 'daily');

      expect(next.isUtc, isFalse);
      expect(next, DateTime(2026, 5, 13, 9, 20, 30, 40, 50));
    });

    test('unsupported frequency is rejected', () {
      expect(
        () => RecurringCalendar.nextOccurrence(
          DateTime.utc(2026, 1, 1),
          'quarterly',
        ),
        throwsArgumentError,
      );
    });
  });
}
