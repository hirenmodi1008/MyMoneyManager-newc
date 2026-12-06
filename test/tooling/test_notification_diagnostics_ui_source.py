import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/finance/presentation/notification_diagnostics_screen.dart"
ROUTER = ROOT / "lib/app/router/app_router.dart"
RECURRING = ROOT / "lib/features/finance/presentation/recurring_screen.dart"
RUNTIME = ROOT / "lib/features/finance/notifications/notification_runtime.dart"


class NotificationDiagnosticsUiSourceTests(unittest.TestCase):
    def test_screen_shows_permission_and_recent_activity(self):
        source = SCREEN.read_text(encoding="utf-8")
        self.assertIn("Device permission", source)
        self.assertIn("Recent activity", source)
        self.assertIn("Request permission", source)
        self.assertIn("Clear", source)

    def test_screen_does_not_render_identifiers_or_financial_payload(self):
        source = SCREEN.read_text(encoding="utf-8")
        for forbidden in ("profile_id", "rule_id", "amount_minor", "account_id"):
            self.assertNotIn(forbidden, source)

    def test_route_and_recurring_entry_point_are_registered(self):
        self.assertIn("/notifications/diagnostics", ROUTER.read_text(encoding="utf-8"))
        self.assertIn("context.push('/notifications/diagnostics')",
                      RECURRING.read_text(encoding="utf-8"))

    def test_runtime_exposes_non_prompting_permission_check(self):
        source = RUNTIME.read_text(encoding="utf-8")
        self.assertIn("Future<bool> hasNotificationPermission()", source)
        method = source.split("Future<bool> hasNotificationPermission()", 1)[1].split("Future<void> initialize()", 1)[0]
        self.assertIn("_gateway.hasPermission()", method)
        self.assertNotIn("requestPermission()", method)
        self.assertIn("diagnostics: this.diagnostics", source)


if __name__ == "__main__":
    unittest.main()
