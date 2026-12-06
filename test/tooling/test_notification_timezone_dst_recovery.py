import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PLANNER = ROOT / "lib/features/finance/notifications/notification_schedule_planner.dart"
PLANNER_TEST = ROOT / "test/features/finance/notifications/notification_schedule_planner_test.dart"
RUNTIME_TEST = ROOT / "test/features/finance/notifications/notification_runtime_test.dart"
DOC = ROOT / "docs/NOTIFICATION_TIMEZONE_DST_RECOVERY_MILESTONE.md"


class NotificationTimezoneDstRecoveryTests(unittest.TestCase):
    def test_recurring_due_instant_is_converted_to_current_local_timezone(self):
        source = PLANNER.read_text(encoding="utf-8")
        self.assertIn("parsedDue.toLocal()", source)
        self.assertIn("dueLocal.subtract(Duration(minutes: leadMinutes))", source)

    def test_daily_summary_uses_calendar_date_construction_not_fixed_24h_steps(self):
        source = PLANNER.read_text(encoding="utf-8")
        self.assertIn("DateTime(\n          localNow.year,", source)
        self.assertIn("localNow.day + dayOffset", source)
        self.assertNotIn("Duration(days: dayOffset)", source)

    def test_planner_has_utc_instant_and_local_wall_clock_tests(self):
        source = PLANNER_TEST.read_text(encoding="utf-8")
        self.assertIn("UTC due instants remain the same instant", source)
        self.assertIn("daily summaries use calendar dates", source)
        self.assertIn("scheduledAt.hour, 9", source)
        self.assertIn("scheduledAt.minute, 30", source)

    def test_app_resume_test_checks_snapshot_reload_and_rescheduling(self):
        source = RUNTIME_TEST.read_text(encoding="utf-8")
        self.assertIn("app resume reloads active profile", source)
        self.assertIn("runtime.onAppResumed()", source)
        self.assertIn("snapshotLoads, initialLoadCount + 1", source)

    def test_document_discloses_timezone_change_while_app_is_closed(self):
        source = DOC.read_text(encoding="utf-8")
        self.assertIn("while the app is not running", source)
        self.assertIn("must be opened/resumed", source)
        self.assertIn("have not been executed", source)


if __name__ == "__main__":
    unittest.main()
