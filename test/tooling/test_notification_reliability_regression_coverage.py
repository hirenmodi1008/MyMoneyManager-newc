import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
COORDINATOR_TEST = ROOT / "test/features/finance/notifications/notification_reconciliation_coordinator_test.dart"
SCHEMA = ROOT / "lib/core/database/finance_schema.dart"


class NotificationReliabilityRegressionCoverageTests(unittest.TestCase):
    def test_coordinator_tests_cover_silent_schedule_loss(self):
        source = COORDINATOR_TEST.read_text(encoding="utf-8")
        self.assertIn("silentlyDropScheduledRequests", source)
        self.assertIn("fails verification when plugin silently drops", source)
        self.assertIn("event.operation == 'verify'", source)

    def test_coordinator_tests_cover_cancel_failure_without_false_success(self):
        source = COORDINATOR_TEST.read_text(encoding="utf-8")
        self.assertIn("failOnCancelId", source)
        self.assertIn("does not report success when stale cancellation fails", source)
        self.assertIn("event.operation == 'reconcile').last.outcome", source)

    def test_journal_failure_is_non_blocking_and_reported(self):
        source = COORDINATOR_TEST.read_text(encoding="utf-8")
        self.assertIn("journal write failure does not block scheduling", source)
        self.assertIn("'journal'", (ROOT / "lib/features/finance/notifications/notification_diagnostics.dart").read_text(encoding="utf-8"))
        self.assertIn("verify').single.outcome", source)


    def test_journal_failure_diagnostic_is_an_allowed_visible_operation(self):
        diagnostics = (ROOT / "lib/features/finance/notifications/notification_diagnostics.dart").read_text(encoding="utf-8")
        screen = (ROOT / "lib/features/finance/presentation/notification_diagnostics_screen.dart").read_text(encoding="utf-8")
        self.assertIn("'journal'", diagnostics)
        self.assertIn("'journal' => 'Save operation history'", screen)

    def test_persistent_verify_operation_is_allowed_by_schema_and_migration(self):
        source = SCHEMA.read_text(encoding="utf-8")
        self.assertIn("operation IN ('reconcile','schedule','cancel','verify')", source)
        self.assertIn("oldVersion < 10 && newVersion >= 10", source)


if __name__ == "__main__":
    unittest.main()
