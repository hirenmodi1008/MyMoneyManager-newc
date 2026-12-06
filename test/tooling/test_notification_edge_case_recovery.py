import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RUNTIME = ROOT / "lib/features/finance/notifications/notification_runtime.dart"
DIAGNOSTICS = ROOT / "lib/features/finance/notifications/notification_diagnostics.dart"


class NotificationEdgeCaseRecoveryTests(unittest.TestCase):
    def test_profile_cleanup_records_pending_query_failure(self):
        source = RUNTIME.read_text(encoding="utf-8")
        method = source.split(
            "Future<void> _cancelProfileNotifications(String profileId)", 1
        )[1].split("Future<void> _enqueue", 1)[0]
        self.assertIn("pendingIdsForProfile(profileId)", method)
        self.assertIn("diagnostics.record(operation: 'cancel', outcome: 'failed')", method)

    def test_profile_cleanup_records_each_cancel_result(self):
        source = RUNTIME.read_text(encoding="utf-8")
        method = source.split(
            "Future<void> _cancelProfileNotifications(String profileId)", 1
        )[1].split("Future<void> _enqueue", 1)[0]
        self.assertIn("outcome: 'success'", method)
        self.assertIn("outcome: 'failed'", method)
        self.assertIn("itemCount: 1", method)

    def test_profile_switch_does_not_advance_after_cleanup_failure(self):
        source = RUNTIME.read_text(encoding="utf-8")
        method = source.split(
            "Future<void> activateProfile(String profileId)", 1
        )[1].split("/// Suspend database access", 1)[0]
        cleanup = method.index("_cancelProfileNotifications(previous)")
        activation = method.index("_activeProfileId = profileId")
        self.assertLess(cleanup, activation)
        self.assertIn("await _cancelProfileNotifications(previous)", method)

    def test_cleanup_failure_is_rethrown_for_retry(self):
        source = RUNTIME.read_text(encoding="utf-8")
        method = source.split(
            "Future<void> _cancelProfileNotifications(String profileId)", 1
        )[1].split("Future<void> _enqueue", 1)[0]
        self.assertGreaterEqual(method.count("rethrow;"), 2)

    def test_diagnostics_support_cancel_success_and_failure(self):
        source = DIAGNOSTICS.read_text(encoding="utf-8")
        self.assertIn("'cancel'", source)
        self.assertIn("'failed'", source)
        self.assertIn("'success'", source)


if __name__ == "__main__":
    unittest.main()
