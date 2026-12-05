from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/recurring_repository.dart"
CALENDAR = ROOT / "lib/features/finance/domain/recurring_calendar.dart"
DART_TEST = ROOT / "test/features/finance/domain/recurring_calendar_test.dart"


class RecurringCalendarUtcTests(unittest.TestCase):
    def test_repository_delegates_to_shared_calendar_calculator(self):
        source = REPOSITORY.read_text()
        self.assertIn("RecurringCalendar.nextOccurrence(due, frequency)", source)

    def test_calendar_preserves_utc_or_local_mode(self):
        source = CALENDAR.read_text()
        self.assertIn("utc: due.isUtc", source)
        self.assertIn("DateTime.utc(", source)
        self.assertIn("return DateTime(", source)

    def test_calendar_preserves_seconds_and_subseconds(self):
        source = CALENDAR.read_text()
        for field in ("due.second", "due.millisecond", "due.microsecond"):
            self.assertIn(field, source)

    def test_month_and_year_boundaries_are_clamped(self):
        source = CALENDAR.read_text()
        self.assertIn("day > lastDay ? lastDay : day", source)
        self.assertIn("'monthly'", source)
        self.assertIn("'yearly'", source)

    def test_dart_tests_cover_utc_daily_monthly_leap_and_invalid_frequency(self):
        source = DART_TEST.read_text()
        for phrase in (
            "daily recurrence preserves UTC mode",
            "monthly recurrence clamps month end",
            "yearly recurrence clamps leap day",
            "unsupported frequency is rejected",
        ):
            self.assertIn(phrase, source)


if __name__ == "__main__":
    unittest.main()
