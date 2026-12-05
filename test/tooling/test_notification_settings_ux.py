from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class NotificationSettingsUxTests(unittest.TestCase):
    def test_settings_route_is_registered(self):
        source = (ROOT / "lib/app/router/app_router.dart").read_text()
        self.assertIn("'/notifications/settings'", source)
        self.assertIn("NotificationSettingsScreen()", source)

    def test_dashboard_has_notification_settings_entry(self):
        source = (ROOT / "lib/features/dashboard/presentation/dashboard_screen.dart").read_text()
        self.assertIn("label: tr('Notifications')", source)
        self.assertIn("'/notifications/settings'", source)

    def test_settings_cover_profile_preferences_and_history_navigation(self):
        source = (ROOT / "lib/features/finance/presentation/notification_settings_screen.dart").read_text()
        for token in (
            "notification_preferences",
            "lead_minutes",
            "daily_summary_enabled",
            "daily_summary_time",
            "hasNotificationPermission()",
            "requestPermission()",
            "refreshActiveProfile()",
            "'/notifications/diagnostics'",
            "'/recurring'",
        ):
            self.assertIn(token, source)

    def test_settings_do_not_claim_delivery_guarantee(self):
        source = (ROOT / "lib/features/finance/presentation/notification_settings_screen.dart").read_text()
        self.assertIn("Exact delivery time is not guaranteed.", source)
        self.assertIn("not proof that the operating system displayed a notification", source)


if __name__ == "__main__":
    unittest.main()
