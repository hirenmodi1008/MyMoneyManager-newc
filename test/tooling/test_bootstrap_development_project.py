import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[2] / "tooling/bootstrap_development_project.py"
SPEC = importlib.util.spec_from_file_location("bootstrap_development_project", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class BootstrapDevelopmentProjectTests(unittest.TestCase):
    def test_dry_run_executes_nothing(self):
        calls = []
        with patch.object(MODULE.shutil, "which", return_value="/usr/bin/flutter"):
            result = MODULE.run_bootstrap(Path.cwd(), apply=False,
                                          runner=lambda *a, **k: calls.append(a))
        self.assertEqual(result, 0)
        self.assertEqual(calls, [])

    def test_apply_runs_generation_then_pub_get(self):
        calls = []
        with patch.object(MODULE.shutil, "which", return_value="/usr/bin/flutter"):
            result = MODULE.run_bootstrap(
                Path.cwd(), apply=True,
                runner=lambda command, **kwargs: calls.append(command) or type("R", (), {"returncode": 0})()
            )
        self.assertEqual(result, 0)
        self.assertEqual(len(calls), 2)
        self.assertIn("generate_native_scaffolding.py", calls[0][1])
        self.assertEqual(calls[1], ["flutter", "pub", "get"])

    def test_build_flag_adds_debug_apk(self):
        commands = MODULE.build_commands(Path.cwd(), build=True)
        self.assertEqual(commands[-1], ["flutter", "build", "apk", "--debug"])

    def test_stops_after_failed_command(self):
        calls = []
        def runner(command, **kwargs):
            calls.append(command)
            return type("R", (), {"returncode": 7})()
        with patch.object(MODULE.shutil, "which", return_value="/usr/bin/flutter"):
            result = MODULE.run_bootstrap(Path.cwd(), apply=True, runner=runner)
        self.assertEqual(result, 7)
        self.assertEqual(len(calls), 1)

    def test_missing_flutter_fails_without_commands(self):
        calls = []
        with patch.object(MODULE.shutil, "which", return_value=None):
            result = MODULE.run_bootstrap(Path.cwd(), apply=True,
                                          runner=lambda *a, **k: calls.append(a))
        self.assertEqual(result, 2)
        self.assertEqual(calls, [])


if __name__ == "__main__":
    unittest.main()
