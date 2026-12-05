import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/features/finance/domain/transaction_timestamp.dart';

void main() {
  group('TransactionTimestamp', () {
    test('captures the current device-local clock value', () {
      final expectedLocal = DateTime(2026, 12, 3, 17, 46, 32);
      final captured = TransactionTimestamp.captureDeviceLocalNow(
        clock: () => expectedLocal,
      );

      expect(captured, expectedLocal);
      expect(captured.isUtc, isFalse);
    });

    test('default current-time capture returns device-local time', () {
      final captured = TransactionTimestamp.captureDeviceLocalNow();

      expect(captured.isUtc, isFalse);
      expect(
        captured.difference(DateTime.now()).inSeconds.abs(),
        lessThan(2),
      );
    });

    test('combines selected date and time without changing either component',
        () {
      final selected = TransactionTimestamp.combineLocalDateAndTime(
        date: DateTime(2026, 12, 3),
        timeSource: DateTime(2020, 1, 1, 17, 46, 32, 123, 456),
      );

      expect(selected.year, 2026);
      expect(selected.month, 12);
      expect(selected.day, 3);
      expect(selected.hour, 17);
      expect(selected.minute, 46);
      expect(selected.second, 32);
      expect(selected.millisecond, 123);
      expect(selected.microsecond, 456);
      expect(selected.isUtc, isFalse);
    });

    test('composed transaction time remains device-local, not UTC', () {
      final selected = TransactionTimestamp.combineLocalDateAndTime(
        date: DateTime(2026, 12, 3),
        timeSource: DateTime(2020, 1, 1, 17, 46),
      );

      expect(selected.isUtc, isFalse);
      expect(selected.timeZoneOffset, DateTime(2026, 12, 3).timeZoneOffset);
    });

    test('combines raw clock components without pre-normalizing them', () {
      final selected = TransactionTimestamp.combineLocalDateAndClock(
        date: DateTime(2026, 12, 3),
        hour: 17,
        minute: 46,
        second: 32,
        millisecond: 123,
        microsecond: 456,
      );

      expect(selected.hour, 17);
      expect(selected.minute, 46);
      expect(selected.second, 32);
      expect(selected.millisecond, 123);
      expect(selected.microsecond, 456);
      expect(selected.isUtc, isFalse);
    });

    test('rejects out-of-range raw clock components', () {
      expect(
        () => TransactionTimestamp.combineLocalDateAndClock(
          date: DateTime(2026, 12, 3),
          hour: 24,
          minute: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => TransactionTimestamp.combineLocalDateAndClock(
          date: DateTime(2026, 12, 3),
          hour: 12,
          minute: 60,
        ),
        throwsArgumentError,
      );
    });

    test('rejects invalid seconds and fractional clock components', () {
      final invalidCases = [
        {'hour': 12, 'minute': 30, 'second': 60},
        {'hour': 12, 'minute': 30, 'second': -1},
        {'hour': 12, 'minute': 30, 'millisecond': 1000},
        {'hour': 12, 'minute': 30, 'millisecond': -1},
        {'hour': 12, 'minute': 30, 'microsecond': 1000},
        {'hour': 12, 'minute': 30, 'microsecond': -1},
      ];

      for (final components in invalidCases) {
        expect(
          () => TransactionTimestamp.combineLocalDateAndClock(
            date: DateTime(2026, 12, 3),
            hour: components['hour'] as int,
            minute: components['minute'] as int,
            second: components['second'] ?? 0,
            millisecond: components['millisecond'] ?? 0,
            microsecond: components['microsecond'] ?? 0,
          ),
          throwsArgumentError,
          reason: 'Should reject $components',
        );
      }
    });

    test('accepts maximum valid seconds and fractional components', () {
      final selected = TransactionTimestamp.combineLocalDateAndClock(
        date: DateTime(2026, 12, 3),
        hour: 23,
        minute: 59,
        second: 59,
        millisecond: 999,
        microsecond: 999,
      );

      expect(selected.hour, 23);
      expect(selected.minute, 59);
      expect(selected.second, 59);
      expect(selected.millisecond, 999);
      expect(selected.microsecond, 999);
    });

    test('local date range includes the full selected end date', () {
      final endDate = DateTime(2026, 12, 3);
      final lastMicrosecond = DateTime(2026, 12, 3, 23, 59, 59, 999, 999);

      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: lastMicrosecond,
          fromDate: endDate,
          toDate: endDate,
        ),
        isTrue,
      );
    });

    test('local date range includes start and excludes following midnight', () {
      final selected = DateTime(2026, 12, 3);
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: selected,
          fromDate: selected,
          toDate: selected,
        ),
        isTrue,
      );
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2026, 12, 4),
          fromDate: selected,
          toDate: selected,
        ),
        isFalse,
      );
    });

    test('local date range rejects reversed dates and missing timestamps', () {
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2026, 12, 3, 12),
          fromDate: DateTime(2026, 12, 4),
          toDate: DateTime(2026, 12, 3),
        ),
        isFalse,
      );
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: null,
          fromDate: DateTime(2026, 12, 3),
        ),
        isFalse,
      );
    });

    test('local date range supports a start date without an end date', () {
      final start = DateTime(2026, 12, 3);
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2026, 12, 2, 23, 59),
          fromDate: start,
        ),
        isFalse,
      );
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2026, 12, 3, 0, 0),
          fromDate: start,
        ),
        isTrue,
      );
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2027, 1, 1),
          fromDate: start,
        ),
        isTrue,
      );
    });

    test('local date range supports an end date without a start date', () {
      final end = DateTime(2026, 12, 3);
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2026, 12, 3, 23, 59, 59, 999, 999),
          toDate: end,
        ),
        isTrue,
      );
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2026, 12, 4),
          toDate: end,
        ),
        isFalse,
      );
    });

    test('local date range handles month and leap-year boundaries', () {
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2024, 2, 29, 23, 59, 59, 999, 999),
          fromDate: DateTime(2024, 2, 29),
          toDate: DateTime(2024, 2, 29),
        ),
        isTrue,
      );
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2024, 3, 1),
          fromDate: DateTime(2024, 2, 29),
          toDate: DateTime(2024, 2, 29),
        ),
        isFalse,
      );
      expect(
        TransactionTimestamp.isWithinLocalDateRange(
          timestamp: DateTime(2026, 1, 1),
          fromDate: DateTime(2025, 12, 31),
          toDate: DateTime(2025, 12, 31),
        ),
        isFalse,
      );
    });

    test('serializes selected local time as UTC ISO-8601', () {
      final selected = DateTime(2026, 12, 3, 17, 46);
      final stored = TransactionTimestamp.toUtcIso8601(selected);
      final parsed = DateTime.parse(stored);

      expect(stored, endsWith('Z'));
      expect(parsed.isUtc, isTrue);
      expect(parsed.toLocal(), selected);
    });

    test('UTC storage preview matches the timestamp used for persistence', () {
      final selected = DateTime(2026, 12, 3, 17, 46, 32, 123, 456);
      final preview = TransactionTimestamp.toUtcIso8601(selected);

      expect(preview, endsWith('Z'));
      expect(DateTime.parse(preview).toLocal(), selected);
      expect(DateTime.parse(preview).toUtc(), selected.toUtc());
    });

    test('formats zero device offset explicitly as UTC+00:00', () {
      expect(
        TransactionTimestamp.formatDeviceUtcOffset(DateTime.utc(2026, 12, 3)),
        'UTC+00:00',
      );
    });

    test('formats the device offset using the selected local date', () {
      final localDate = DateTime(2026, 12, 3, 17, 46);
      final offset = localDate.timeZoneOffset;
      final totalMinutes = offset.inMinutes.abs();
      final sign = offset.isNegative ? '-' : '+';
      final expected =
          'UTC$sign${(totalMinutes ~/ 60).toString().padLeft(2, '0')}:'
          '${(totalMinutes % 60).toString().padLeft(2, '0')}';

      expect(
        TransactionTimestamp.formatDeviceUtcOffset(localDate),
        expected,
      );
    });

    test('parses stored timestamp for device-local display', () {
      final displayed = TransactionTimestamp.parseForDeviceDisplay(
        '2026-12-03T12:16:00.000Z',
      );

      expect(displayed, isNotNull);
      expect(displayed!.isUtc, isFalse);
      expect(displayed.toUtc(), DateTime.utc(2026, 12, 3, 12, 16));
    });

    test('returns null for missing, malformed, or timezone-free timestamps',
        () {
      expect(TransactionTimestamp.parseForDeviceDisplay(null), isNull);
      expect(TransactionTimestamp.parseForDeviceDisplay(''), isNull);
      expect(TransactionTimestamp.parseForDeviceDisplay('not-a-date'), isNull);
      expect(
        TransactionTimestamp.parseForDeviceDisplay('2026-12-03T17:46:00'),
        isNull,
      );
      expect(
        TransactionTimestamp.parseForDeviceDisplay('2026-12-03'),
        isNull,
      );
    });

    test('accepts an explicit numeric UTC offset', () {
      final displayed = TransactionTimestamp.parseForDeviceDisplay(
        '2026-12-03T17:46:00+05:30',
      );

      expect(displayed, isNotNull);
      expect(displayed!.toUtc(), DateTime.utc(2026, 12, 3, 12, 16));
    });

    test('preserves fractional-second precision through UTC conversion', () {
      for (final fraction in [
        '1',
        '12',
        '123',
        '1234',
        '12345',
        '123456',
      ]) {
        final value = '2026-12-03T12:16:00.$fraction' 'Z';
        final displayed = TransactionTimestamp.parseForDeviceDisplay(value);

        expect(displayed, isNotNull, reason: 'Should accept $value');
        expect(
          displayed!.toUtc().millisecond * 1000 +
              displayed.toUtc().microsecond,
          int.parse(fraction.padRight(6, '0')),
          reason: 'Should preserve microseconds for $value',
        );
      }
    });

    test('rejects fractional seconds beyond microsecond precision', () {
      expect(
        TransactionTimestamp.parseForDeviceDisplay(
          '2026-12-03T12:16:00.1234567Z',
        ),
        isNull,
      );
    });

    test('equivalent UTC and India-offset timestamps identify same instant',
        () {
      final utc = TransactionTimestamp.parseForDeviceDisplay(
        '2026-12-03T12:16:00Z',
      );
      final indiaOffset = TransactionTimestamp.parseForDeviceDisplay(
        '2026-12-03T17:46:00+05:30',
      );

      expect(utc, isNotNull);
      expect(indiaOffset, isNotNull);
      expect(utc!.toUtc(), indiaOffset!.toUtc());
    });

    test('rejects invalid calendar components and timezone offsets', () {
      for (final value in [
        '2026-02-30T12:00:00Z',
        '2025-02-29T12:00:00Z',
        '2026-13-01T12:00:00Z',
        '2026-12-03T24:00:00Z',
        '2026-12-03T12:60:00Z',
        '2026-12-03T12:00:60Z',
        '2026-12-03T12:00:00+05:99',
        '2026-12-03T12:00:00+24:00',
      ]) {
        expect(
          TransactionTimestamp.parseForDeviceDisplay(value),
          isNull,
          reason: 'Should reject $value',
        );
      }
    });

    test('accepts valid Gregorian leap day', () {
      expect(
        TransactionTimestamp.parseForDeviceDisplay(
          '2024-02-29T12:00:00Z',
        ),
        isNotNull,
      );
    });
  });
}
