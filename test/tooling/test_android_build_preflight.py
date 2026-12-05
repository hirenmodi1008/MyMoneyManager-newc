import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[2] / "tooling/android_build_preflight.py"
SPEC = importlib.util.spec_from_file_location("android_preflight", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class AndroidBuildPreflightTests(unittest.TestCase):
    def test_detects_missing_android_toolchain(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            with patch.object(MODULE, "command_available", return_value=False):
                with patch.dict(MODULE.os.environ, {}, clear=True):
                    result = MODULE.inspect(root)
        self.assertFalse(result["ready_for_android_build"])
        self.assertFalse(next(x for x in result["checks"] if x["name"] == "Flutter CLI available")["passed"])

    def test_accepts_complete_android_configuration_and_mock_toolchain(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager").mkdir(parents=True)
            (root / "android/gradle/wrapper").mkdir(parents=True)
            (root / "android/app").mkdir(parents=True, exist_ok=True)
            (root / "android/app/build.gradle.kts").write_text(
                f'android {{ namespace = "{MODULE.APP_ID}"\n defaultConfig {{ applicationId = "{MODULE.APP_ID}" }}\n'
                ' compileOptions { isCoreLibraryDesugaringEnabled = true } }\n'
                'dependencies { coreLibraryDesugaring("desugar_jdk_libs") }'
            )
            (root / "android/settings.gradle.kts").write_text("pluginManagement {}")
            (root / "android/gradle/wrapper/gradle-wrapper.properties").write_text(
                "distributionUrl=https\\://services.gradle.org/distributions/gradle-8.7-all.zip"
            )
            (root / "android/gradle/wrapper/gradle-wrapper.jar").write_bytes(b"jar")
            (root / "android/gradlew").write_text("#!/bin/sh")
            (root / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").write_text(
                f"package {MODULE.APP_ID}\nclass MainActivity"
            )
            (root / "android/app/src/main/AndroidManifest.xml").write_text(
                'android.permission.POST_NOTIFICATIONS android.permission.RECEIVE_BOOT_COMPLETED '
                'ScheduledNotificationReceiver ScheduledNotificationBootReceiver'
            )
            sdk = root / "android-sdk"
            sdk.mkdir()
            with patch.object(MODULE, "command_available", return_value=True):
                with patch.dict(MODULE.os.environ, {"ANDROID_HOME": str(sdk)}, clear=True):
                    result = MODULE.inspect(root)
        self.assertTrue(result["ready_for_android_build"], result)

    def test_json_report_contains_check_counts(self):
        with tempfile.TemporaryDirectory() as temporary:
            with patch.object(MODULE, "command_available", return_value=False):
                with patch.dict(MODULE.os.environ, {}, clear=True):
                    result = MODULE.inspect(Path(temporary))
        self.assertEqual(result["check_count"], len(result["checks"]))
        self.assertEqual(result["passed_count"] + result["failed_count"], result["check_count"])


if __name__ == "__main__":
    unittest.main()
