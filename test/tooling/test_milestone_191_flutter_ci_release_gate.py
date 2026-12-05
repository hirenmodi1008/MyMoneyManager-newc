from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github" / "workflows" / "flutter-ci.yml"
DOC = ROOT / "docs" / "MILESTONE_191_INTEGRATED_FLUTTER_CI_AND_RELEASE_GATE.md"


class FlutterCiReleaseGateTests(unittest.TestCase):
    def setUp(self):
        self.workflow = WORKFLOW.read_text()
        self.doc = DOC.read_text()

    def test_separate_android_and_ios_jobs_exist(self):
        self.assertIn("  android:", self.workflow)
        self.assertIn("  ios:", self.workflow)
        self.assertIn("runs-on: ubuntu-latest", self.workflow)
        self.assertIn("runs-on: macos-latest", self.workflow)

    def test_both_jobs_use_pinned_flutter_version(self):
        self.assertEqual(self.workflow.count("flutter-version-file: .flutter-version"), 2)

    def test_both_jobs_run_format_analysis_and_flutter_tests(self):
        self.assertEqual(self.workflow.count("./scripts/verify_flutter.sh --android"), 1)
        self.assertEqual(self.workflow.count("./scripts/verify_flutter.sh --ios"), 1)
        verify_script = (ROOT / "scripts" / "verify_flutter.sh").read_text()
        self.assertIn("dart format --output=none --set-exit-if-changed", verify_script)
        self.assertIn("flutter analyze --fatal-infos", verify_script)
        self.assertIn("flutter test --reporter expanded", verify_script)

    def test_android_artifact_is_built_and_uploaded(self):
        self.assertIn("flutter build apk --debug", (ROOT / "scripts" / "verify_flutter.sh").read_text())
        self.assertIn("build/app/outputs/flutter-apk/app-debug.apk", self.workflow)

    def test_ios_simulator_artifact_is_built_and_uploaded(self):
        self.assertIn("flutter build ios --simulator --no-codesign", (ROOT / "scripts" / "verify_flutter.sh").read_text())
        self.assertIn("build/ios/iphonesimulator/Runner.app", self.workflow)

    def test_workflow_has_read_only_permissions_and_bounded_jobs(self):
        self.assertIn("  contents: read", self.workflow)
        self.assertEqual(self.workflow.count("timeout-minutes: 60"), 2)

    def test_document_does_not_claim_hosted_ci_passed(self):
        self.assertIn("NOT been triggered", self.doc)
        self.assertIn("No hosted CI result is claimed", self.doc)
        self.assertIn("do not replace", self.doc)


if __name__ == "__main__":
    unittest.main()
