import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RUNTIME = ROOT / "lib/features/finance/notifications/notification_runtime.dart"
SCREEN = ROOT / "lib/features/finance/presentation/notification_diagnostics_screen.dart"
DART_RUNTIME_TEST = ROOT / "test/features/finance/notifications/notification_runtime_test.dart"


class NotificationPendingVisibilityTests(unittest.TestCase):
    def test_runtime_inspection_is_read_only_and_uses_os_pending_ids(self):
        source = RUNTIME.read_text()
        self.assertIn("Future<List<NotificationPendingStatus>> inspectPendingSchedule()", source)
        self.assertIn("_gateway.pendingIdsForProfile(profileId)", source)
        self.assertIn("isPending: pendingIds.contains(item.id)", source)
        self.assertIn("return List.unmodifiable(result)", source)

    def test_runtime_does_not_claim_absence_means_delivery(self):
        source = RUNTIME.read_text()
        self.assertIn("may have fired, been dismissed, expired, or been removed", source)
        self.assertNotIn("deliveredAt", source)
        self.assertNotIn("wasDelivered", source)

    def test_queued_budget_alerts_are_included_by_stable_profile_id(self):
        source = RUNTIME.read_text()
        self.assertIn("rule['budget_alert_queued'] != true", source)
        self.assertIn("'reminder:$profileId:$ruleId'", source)
        self.assertIn("kind: 'budget_threshold'", source)

    def test_diagnostics_screen_shows_pending_and_unknown_state(self):
        source = SCREEN.read_text()
        self.assertIn("Current OS pending status", source)
        self.assertIn("Pending with operating system", source)
        self.assertIn("Not in operating-system pending list", source)
        self.assertIn("does not tell us whether it was delivered, dismissed, expired, or removed", source)

    def test_history_labels_separate_plugin_acceptance_and_os_verification(self):
        source = SCREEN.read_text()
        self.assertIn("Plugin accepted schedule request", source)
        self.assertIn("Plugin accepted cancellation request", source)
        self.assertIn("OS pending list verified", source)

    def test_screen_refreshes_pending_status_from_user_action_and_initial_load(self):
        source = SCREEN.read_text()
        self.assertIn("await _refreshPendingSchedule()", source)
        self.assertIn("onPressed: _pendingLoading ? null : _refreshPendingSchedule", source)

    def test_dart_runtime_tests_cover_pending_absent_and_queued_budget_cases(self):
        source = DART_RUNTIME_TEST.read_text()
        self.assertIn("pending inspection reports only OS-listed state, not delivery", source)
        self.assertIn("pending inspection marks absent OS request as not pending", source)
        self.assertIn("queued budget alert appears in pending inspection without rescheduling", source)

    def test_status_payload_does_not_expose_financial_or_notification_content(self):
        source = RUNTIME.read_text()
        status_class = source.split("class NotificationPendingStatus", 1)[1].split("/// A profile", 1)[0]
        self.assertIn("String kind", status_class)
        self.assertIn("bool isPending", status_class)
        self.assertNotIn("amount", status_class)
        self.assertNotIn("title", status_class)
        self.assertNotIn("body", status_class)


if __name__ == "__main__":
    unittest.main()
