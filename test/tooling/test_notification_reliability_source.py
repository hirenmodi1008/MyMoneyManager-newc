import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/features/finance/notifications/notification_reconciliation_coordinator.dart"
RUNTIME = ROOT / "lib/features/finance/notifications/notification_runtime.dart"


class NotificationReliabilitySourceTests(unittest.TestCase):
    def test_desired_schedules_are_applied_before_stale_cancellations(self):
        source = SOURCE.read_text(encoding="utf-8")
        schedule_position = source.index("for (final notification in plan.schedules)")
        cancel_position = source.index("for (final id in plan.cancellationIds)")
        self.assertLess(schedule_position, cancel_position)

    def test_failure_safe_order_is_documented(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("If any schedule fails", source)
        self.assertIn("Only prune obsolete IDs after every desired schedule", source)

    def test_failed_native_initialization_can_be_retried(self):
        source = RUNTIME.read_text(encoding="utf-8")
        method = source.split("Future<void> initialize() async", 1)[1].split(
            "/// Call only from a user action", 1
        )[0]
        self.assertIn("final existing = _initialization", method)
        self.assertIn("_initialization = attempt", method)
        self.assertIn("_initialization = null", method)
        self.assertIn("rethrow", method)

    def test_concurrent_initialization_reuses_in_flight_future(self):
        source = RUNTIME.read_text(encoding="utf-8")
        method = source.split("Future<void> initialize() async", 1)[1].split(
            "/// Call only from a user action", 1
        )[0]
        self.assertIn("if (existing != null)", method)
        self.assertIn("return existing", method)
        self.assertIn("final attempt = _gateway.initialize()", method)


if __name__ == "__main__":
    unittest.main()
