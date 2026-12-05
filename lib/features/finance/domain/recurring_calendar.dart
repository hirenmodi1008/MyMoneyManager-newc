/// Calendar-based recurrence calculations for reminders.
///
/// Stored due dates are UTC instants. This helper preserves the DateTime mode
/// (UTC or local) and all clock components while advancing calendar dates.
abstract final class RecurringCalendar {
  static DateTime nextOccurrence(DateTime due, String frequency) {
    final targetYear = frequency == 'yearly' ? due.year + 1 : due.year;
    final targetMonth = switch (frequency) {
      'daily' || 'weekly' => due.month,
      'monthly' => due.month + 1,
      'yearly' => due.month,
      _ => throw ArgumentError.value(frequency, 'frequency'),
    };

    final targetDay = switch (frequency) {
      'daily' => due.day + 1,
      'weekly' => due.day + 7,
      'monthly' || 'yearly' => _clampDay(
          year: targetYear,
          month: targetMonth,
          day: due.day,
          utc: due.isUtc,
        ),
      _ => throw ArgumentError.value(frequency, 'frequency'),
    };

    return _construct(
      utc: due.isUtc,
      year: targetYear,
      month: targetMonth,
      day: targetDay,
      hour: due.hour,
      minute: due.minute,
      second: due.second,
      millisecond: due.millisecond,
      microsecond: due.microsecond,
    );
  }

  static int _clampDay({
    required int year,
    required int month,
    required int day,
    required bool utc,
  }) {
    final lastDay = utc
        ? DateTime.utc(year, month + 1, 0).day
        : DateTime(year, month + 1, 0).day;
    return day > lastDay ? lastDay : day;
  }

  static DateTime _construct({
    required bool utc,
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
    required int second,
    required int millisecond,
    required int microsecond,
  }) {
    if (utc) {
      return DateTime.utc(
        year,
        month,
        day,
        hour,
        minute,
        second,
        millisecond,
        microsecond,
      );
    }
    return DateTime(
      year,
      month,
      day,
      hour,
      minute,
      second,
      millisecond,
      microsecond,
    );
  }
}
