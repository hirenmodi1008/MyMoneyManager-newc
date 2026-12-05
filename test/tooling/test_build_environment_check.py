import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[2] / "tooling/check_build_environment.py"
SPEC = importlib.util.spec_from_file_location("build_environment_check", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class BuildEnvironmentCheckTests(unittest.TestCase):
    def test_reports_toolchain_absence_without_throwing(self):
        with patch.object(MODULE, "command_version", return_value=None):
            with patch.dict(MODULE.os.environ, {}, clear=True):
                result = MODULE.inspect_environment()
        self.assertFalse(result["flutter"]["available"])
        self.assertFalse(result["android_sdk"]["available"])
        self.assertFalse(result["xcodebuild"]["available"])
        self.assertFalse(result["cocoapods"]["available"])

    def test_android_sdk_requires_existing_configured_directory(self):
        with patch.object(MODULE, "command_version", return_value=None):
            with patch.dict(MODULE.os.environ, {"ANDROID_HOME": "/path/that/does/not/exist"}, clear=True):
                result = MODULE.inspect_environment()
        self.assertFalse(result["android_sdk"]["available"])
        self.assertTrue(result["android_sdk"]["path_configured"])
        self.assertFalse(result["android_sdk"]["path_exists"])

    def test_text_report_never_claims_build_success(self):
        result = {
            "flutter": {"available": False, "version": None},
            "dart": {"available": False, "version": None},
            "java": {"available": True, "version": 'openjdk version "17"'},
            "android_sdk": {"available": False, "path_configured": False, "path_exists": False},
            "adb": {"available": False, "version": None},
            "xcodebuild": {"available": False, "version": None},
            "cocoapods": {"available": False, "version": None},
        }
        rendered = MODULE.render(result)
        self.assertIn("Android: NOT READY", rendered)
        self.assertIn("iOS: NOT READY", rendered)
        self.assertIn("does not compile the app", rendered)


if __name__ == "__main__":
    unittest.main()
