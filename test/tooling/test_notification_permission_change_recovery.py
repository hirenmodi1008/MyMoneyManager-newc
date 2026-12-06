import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SETTINGS = ROOT / "lib/features/finance/presentation/notification_settings_screen.dart"
RUNTIME = ROOT / "lib/features/finance/notifications/notification_runtime.dart"
APP = ROOT / "lib/app/app.dart"


class NotificationPermissionChangeRecoveryTests(unittest.TestCase):
    def test_settings_screen_observes_app_lifecycle(self):
        source = SETTINGS.read_text(encoding="utf-8")
        self.assertIn("with WidgetsBindingObserver", source)
        self.assertIn("WidgetsBinding.instance.addObserver(this)", source)
        self.assertIn("WidgetsBinding.instance.removeObserver(this)", source)
        self.assertIn("state == AppLifecycleState.resumed", source)

    def test_permission_status_is_rechecked_after_returning_to_app(self):
        source = SETTINGS.read_text(encoding="utf-8")
        resume = source.split("void didChangeAppLifecycleState", 1)[1].split(
            "Future<void> _refreshPermissionStatus", 1
        )[0]
        self.assertIn("_refreshPermissionStatus()", resume)
        refresh = source.split("Future<void> _refreshPermissionStatus", 1)[1].split(
            "@override", 1
        )[0]
        self.assertIn("hasNotificationPermission()", refresh)
        self.assertIn("setState(() => _permission = permission)", refresh)

    def test_permission_request_reads_back_authoritative_status(self):
        source = SETTINGS.read_text(encoding="utf-8")
        method = source.split("Future<void> _requestPermission()", 1)[1].split(
            "@override", 1
        )[0]
        self.assertIn("runtime.requestPermission()", method)
        self.assertIn("runtime.hasNotificationPermission()", method)
        self.assertIn("currentPermission", method)

    def test_permission_request_reconciles_schedule_on_both_outcomes(self):
        source = RUNTIME.read_text(encoding="utf-8")
        method = source.split("Future<bool> requestPermission()", 1)[1].split(
            "Future<void> activateProfile", 1
        )[0]
        self.assertIn("if (_activeProfileId != null)", method)
        self.assertIn("await refreshActiveProfile()", method)

    def test_app_resume_triggers_runtime_reconciliation(self):
        source = APP.read_text(encoding="utf-8")
        self.assertIn("_notificationRuntime.onAppResumed()", source)


if __name__ == "__main__":
    unittest.main()
