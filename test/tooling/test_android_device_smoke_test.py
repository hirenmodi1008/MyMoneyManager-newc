import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[2] / "tooling/android_device_smoke_test.py"
SPEC = importlib.util.spec_from_file_location("android_device_smoke_test", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class AndroidDeviceSmokeTestTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.apk = Path(self.tmp.name) / "app-debug.apk"
        self.apk.write_bytes(b"test apk placeholder")

    def tearDown(self):
        self.tmp.cleanup()

    def test_dry_run_does_not_install(self):
        calls = []
        def runner(command, **kwargs):
            calls.append(command)
            return type("R", (), {"returncode": 0, "stdout": "List of devices attached\nabc\tdevice\n", "stderr": ""})()
        with patch.object(MODULE.shutil, "which", return_value="/sdk/platform-tools/adb"):
            result = MODULE.run_smoke_test(self.apk, runner=runner)
        self.assertEqual(result, 0)
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0][-1], "devices")

    def test_install_runs_install_launch_and_package_path(self):
        calls = []
        def runner(command, **kwargs):
            calls.append(command)
            stdout = "List of devices attached\nabc\tdevice\n" if command[-1] == "devices" else "package:/data/app/base.apk"
            return type("R", (), {"returncode": 0, "stdout": stdout, "stderr": ""})()
        with patch.object(MODULE.shutil, "which", return_value="/sdk/adb"):
            result = MODULE.run_smoke_test(self.apk, install=True, runner=runner)
        self.assertEqual(result, 0)
        self.assertEqual(len(calls), 4)
        self.assertIn("install", calls[1])
        self.assertIn("monkey", calls[2])
        self.assertIn("path", calls[3])

    def test_multiple_devices_requires_serial(self):
        def runner(command, **kwargs):
            return type("R", (), {"returncode": 0, "stdout": "List of devices attached\na\tdevice\nb\tdevice\n", "stderr": ""})()
        with patch.object(MODULE.shutil, "which", return_value="/sdk/adb"):
            result = MODULE.run_smoke_test(self.apk, runner=runner)
        self.assertEqual(result, 3)

    def test_missing_apk_fails(self):
        with patch.object(MODULE.shutil, "which", return_value="/sdk/adb"):
            result = MODULE.run_smoke_test(self.apk.parent / "missing.apk")
        self.assertEqual(result, 2)

    def test_missing_adb_fails(self):
        with patch.object(MODULE.shutil, "which", return_value=None):
            result = MODULE.run_smoke_test(self.apk)
        self.assertEqual(result, 2)


if __name__ == "__main__":
    unittest.main()
