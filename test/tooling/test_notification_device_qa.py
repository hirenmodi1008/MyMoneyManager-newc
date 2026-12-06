import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tool/capture_notification_device_qa.sh"
DOC = ROOT / "docs/NOTIFICATION_DEVICE_QA_RELIABILITY_MILESTONE.md"
MANIFEST = ROOT / "android/app/src/main/AndroidManifest.xml"


class NotificationDeviceQaTests(unittest.TestCase):
    def test_capture_script_is_read_only_and_captures_required_evidence(self):
        source = SCRIPT.read_text(encoding="utf-8")
        for required in (
            "dumpsys package",
            "dumpsys notification",
            "dumpsys alarm",
            "cmd appops get",
            "dumpsys deviceidle",
            "persist.sys.timezone",
            "pidof",
        ):
            self.assertIn(required, source)
        for forbidden_command in (
            "shell pm grant",
            "shell pm revoke",
            "shell pm clear",
            "shell am force-stop",
            "shell reboot",
            "shell cmd alarm",
        ):
            self.assertNotIn(forbidden_command, source)

    def test_script_checks_adb_and_authorized_device(self):
        source = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("command -v", source)
        self.assertIn('get-state', source)
        self.assertIn("No authorized Android device", source)

    def test_protocol_covers_high_risk_lifecycle_scenarios(self):
        source = DOC.read_text(encoding="utf-8")
        for scenario in (
            "Permission revoked",
            "Reboot",
            "Timezone change",
            "App locked/background",
            "Force-stop",
            "Profile switch",
            "30-day summary window",
            "Long inactivity",
        ):
            self.assertIn(scenario, source)

    def test_android_manifest_declares_notification_boot_restore(self):
        source = MANIFEST.read_text(encoding="utf-8")
        self.assertIn("ScheduledNotificationBootReceiver", source)
        self.assertIn("android.permission.RECEIVE_BOOT_COMPLETED", source)
        self.assertIn("android.intent.action.BOOT_COMPLETED", source)


if __name__ == "__main__":
    unittest.main()
