import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DIAGNOSTICS = ROOT / "lib/features/finance/notifications/notification_diagnostics.dart"
COORDINATOR = ROOT / "lib/features/finance/notifications/notification_reconciliation_coordinator.dart"
RUNTIME = ROOT / "lib/features/finance/notifications/notification_runtime.dart"


class NotificationDiagnosticsSourceTests(unittest.TestCase):
    def test_diagnostics_allowlist_and_bounded_buffer_exist(self):
        source = DIAGNOSTICS.read_text(encoding="utf-8")
        self.assertIn("_allowedOperations", source)
        self.assertIn("_allowedOutcomes", source)
        self.assertIn("capacity", source)
        self.assertIn("_events.removeRange", source)
        self.assertNotIn("profileId", source)
        self.assertNotIn("notificationId", source)

    def test_coordinator_records_success_and_failure_without_error_text(self):
        source = COORDINATOR.read_text(encoding="utf-8")
        self.assertIn("outcome: 'failed'", source)
        self.assertIn("outcome: 'success'", source)
        self.assertIn("catch (_)", source)
        self.assertNotIn("error.toString()", source)

    def test_runtime_accepts_injected_diagnostics(self):
        source = RUNTIME.read_text(encoding="utf-8")
        self.assertIn("NotificationDiagnostics? diagnostics", source)
        self.assertIn("diagnostics: this.diagnostics", source)


if __name__ == "__main__":
    unittest.main()
