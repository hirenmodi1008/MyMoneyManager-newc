import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RECURRING = ROOT / "lib/features/finance/presentation/recurring_screen.dart"
SETTINGS = ROOT / "lib/features/finance/presentation/notification_settings_screen.dart"
RUNTIME = ROOT / "lib/features/finance/notifications/notification_runtime.dart"
PLANNER = ROOT / "lib/features/finance/notifications/notification_schedule_planner.dart"
GATEWAY = ROOT / "lib/features/finance/notifications/flutter_local_notifications_gateway.dart"
APP = ROOT / "lib/app/app.dart"
PROFILES = ROOT / "lib/features/profiles/presentation/profiles_screen.dart"


class NotificationEndToEndIntegrationReviewTests(unittest.TestCase):
    def test_preference_save_checks_permission_before_requesting_it(self):
        source = SETTINGS.read_text(encoding="utf-8")
        check = source.index("var permission = await runtime.hasNotificationPermission()")
        request = source.index("permission = await runtime.requestPermission()", check)
        self.assertLess(check, request)
        self.assertIn("if (_enabled && !permission)", source)

    def test_preference_ui_does_not_claim_delivery_is_guaranteed(self):
        source = SETTINGS.read_text(encoding="utf-8")
        self.assertIn("Exact delivery time is not guaranteed.", source)
        self.assertIn("not proof that the operating system displayed a notification", source)
        self.assertNotIn("Reminder notifications are enabled.", source)

    def test_runtime_resume_and_profile_activation_are_connected(self):
        runtime = RUNTIME.read_text(encoding="utf-8")
        app = APP.read_text(encoding="utf-8")
        profiles = PROFILES.read_text(encoding="utf-8")
        self.assertIn("Future<void> onAppResumed() => refreshActiveProfile()", runtime)
        self.assertIn("_notificationRuntime.onAppResumed()", app)
        self.assertIn("notificationRuntime.activateProfile(profile.id)", profiles)
        self.assertIn("notificationRuntime.suspendProfile(activeProfileId)", app)
        self.assertIn("Future<void> suspendProfile(String profileId)", runtime)
        suspend_method = runtime.split("Future<void> suspendProfile(String profileId)", 1)[1].split("Future<void> deactivateProfile(String profileId)", 1)[0]
        self.assertNotIn("_cancelProfileNotifications", suspend_method)

    def test_schedule_gateway_uses_planned_instant_and_platform_permission(self):
        gateway = GATEWAY.read_text(encoding="utf-8")
        self.assertIn("notification.scheduledAt.toUtc()", gateway)
        self.assertIn("areNotificationsEnabled()", gateway)
        self.assertIn("requestNotificationsPermission()", gateway)

    def test_daily_summary_uses_rolling_window_and_resume_reconciliation(self):
        planner = PLANNER.read_text(encoding="utf-8")
        runtime = RUNTIME.read_text(encoding="utf-8")
        gateway = GATEWAY.read_text(encoding="utf-8")
        self.assertIn("dayOffset <= 30", planner)
        self.assertIn("daily-summary:$profileId:$dateKey", planner)
        self.assertIn("onAppResumed() => refreshActiveProfile()", runtime)
        self.assertNotIn("matchDateTimeComponents", gateway)
        self.assertNotIn("periodicallyShow", gateway)


if __name__ == "__main__":
    unittest.main()
