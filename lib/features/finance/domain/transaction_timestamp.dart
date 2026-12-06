/// Helpers for converting between device-local transaction input and UTC storage.
///
/// A Dart local [DateTime] represents an instant interpreted in the device's
/// current local timezone. The timezone identifier itself is not retained.
abstract final class TransactionTimestamp {
  /// Captures the device clock at the moment this method is called.
  static DateTime captureDeviceLocalNow({
    DateTime Function()? clock,
  }) =>
      (clock ?? DateTime.now)();

  /// Combines a calendar date and clock time while keeping device-local mode.
  static DateTime combineLocalDateAndTime({
    required DateTime date,
    required DateTime timeSource,
  }) {
    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      timeSource.hour,
      timeSource.minute,
      timeSource.second,
      timeSource.millisecond,
      timeSource.microsecond,
    );

    // Some device timezones move clocks forward and contain local wall-clock
    // times that never occurred. Dart normalizes those values; reject the
    // normalization instead of silently saving a different transaction time.
    final componentsMatch = selected.year == date.year &&
        selected.month == date.month &&
        selected.day == date.day &&
        selected.hour == timeSource.hour &&
        selected.minute == timeSource.minute &&
        selected.second == timeSource.second &&
        selected.millisecond == timeSource.millisecond &&
        selected.microsecond == timeSource.microsecond;
    if (!componentsMatch) {
      throw ArgumentError.value(
        '${date.year}-${date.month}-${date.day} '
            '${timeSource.hour}:${timeSource.minute}',
        'localDateTime',
        'This local time does not exist in the device timezone.',
      );
    }
    return selected;
  }

  /// Combines a date with raw clock components before constructing a local
  /// [DateTime]. Passing raw values is important: constructing a DateTime
  /// first can normalize a nonexistent wall-clock time before it is checked.
  static DateTime combineLocalDateAndClock({
    required DateTime date,
    required int hour,
    required int minute,
    int second = 0,
    int millisecond = 0,
    int microsecond = 0,
  }) {
    if (hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59 ||
        second < 0 ||
        second > 59 ||
        millisecond < 0 ||
        millisecond > 999 ||
        microsecond < 0 ||
        microsecond > 999) {
      throw ArgumentError('Invalid local clock components.');
    }

    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      hour,
      minute,
      second,
      millisecond,
      microsecond,
    );
    final componentsMatch = selected.year == date.year &&
        selected.month == date.month &&
        selected.day == date.day &&
        selected.hour == hour &&
        selected.minute == minute &&
        selected.second == second &&
        selected.millisecond == millisecond &&
        selected.microsecond == microsecond;
    if (!componentsMatch) {
      throw ArgumentError.value(
        '${date.year}-${date.month}-${date.day} $hour:$minute',
        'localDateTime',
        'This local time does not exist in the device timezone.',
      );
    }
    return selected;
  }

  /// Checks a device-local timestamp against inclusive calendar-date filters.
  ///
  /// The start date is inclusive. The end date is inclusive by comparing
  /// against the start of the following local calendar day (exclusive).
  /// A reversed date range, or a missing timestamp, never matches.
  static bool isWithinLocalDateRange({
    required DateTime? timestamp,
    DateTime? fromDate,
    DateTime? toDate,
  }) {
    if (timestamp == null) return false;

    final startInclusive = fromDate == null
        ? null
        : DateTime(fromDate.year, fromDate.month, fromDate.day);
    final endExclusive = toDate == null
        ? null
        : DateTime(toDate.year, toDate.month, toDate.day + 1);

    if (startInclusive != null &&
        endExclusive != null &&
        !startInclusive.isBefore(endExclusive)) {
      return false;
    }
    if (startInclusive != null && timestamp.isBefore(startInclusive)) {
      return false;
    }
    if (endExclusive != null && !timestamp.isBefore(endExclusive)) {
      return false;
    }
    return true;
  }

  /// Serializes a selected local instant as an unambiguous UTC ISO-8601 value.
  static String toUtcIso8601(DateTime selectedLocalDateTime) =>
      selectedLocalDateTime.toUtc().toIso8601String();

  /// Formats the device's UTC offset at the supplied local date/time.
  ///
  /// The offset is date-specific because some regions change their offset
  /// seasonally. This displays an offset, not an IANA timezone identifier.
  static String formatDeviceUtcOffset(DateTime localDateTime) {
    final offset = localDateTime.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final totalMinutes = offset.inMinutes.abs();
    final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    return 'UTC$sign$hours:$minutes';
  }

  /// Converts a stored UTC/offset ISO-8601 timestamp to the current device zone.
  static DateTime? parseForDeviceDisplay(String? storedTimestamp) {
    if (storedTimestamp == null || storedTimestamp.isEmpty) return null;

    // Require an explicit timezone and validate every component before
    // DateTime.tryParse, which may normalize out-of-range calendar values.
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d{1,6})?(?:Z|([+-])(\d{2}):(\d{2}))$',
    ).firstMatch(storedTimestamp);
    if (match == null) return null;

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final second = int.parse(match.group(6)!);

    if (year == 0 || month < 1 || month > 12) return null;
    if (hour > 23 || minute > 59 || second > 59) return null;

    final isLeapYear = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
    final daysInMonth = switch (month) {
      2 => isLeapYear ? 29 : 28,
      4 || 6 || 9 || 11 => 30,
      _ => 31,
    };
    if (day < 1 || day > daysInMonth) return null;

    final offsetHourText = match.group(8);
    final offsetMinuteText = match.group(9);
    if (offsetHourText != null && offsetMinuteText != null) {
      final offsetHour = int.parse(offsetHourText);
      final offsetMinute = int.parse(offsetMinuteText);
      if (offsetHour > 23 || offsetMinute > 59) return null;
    }

    return DateTime.tryParse(storedTimestamp)?.toLocal();
  }
}
