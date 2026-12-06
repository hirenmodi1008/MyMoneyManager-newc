from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class Milestone208PlatformValidationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.script = (ROOT / "scripts/verify_flutter.sh").read_text()
        cls.workflow = (ROOT / ".github/workflows/flutter-ci.yml").read_text()
        cls.preflight = (ROOT / "tooling/android_build_preflight.py").read_text()

    def test_flutter_version_is_pinned_and_checked(self):
        self.assertTrue((ROOT / ".flutter-version").is_file())
        self.assertIn('EXPECTED_VERSION="$(tr -d', self.script)
        self.assertIn('ACTUAL_VERSION="$(flutter --version --machine', self.script)
        self.assertIn('if [ "$ACTUAL_VERSION" != "$EXPECTED_VERSION" ]', self.script)

    def test_format_analyze_and_tests_include_integration_test_when_present(self):
        self.assertIn('FORMAT_PATHS+=(integration_test)', self.script)
        self.assertIn('dart format --output=none --set-exit-if-changed', self.script)
        self.assertIn('flutter analyze --fatal-infos', self.script)
        self.assertIn('flutter test --reporter expanded', self.script)

    def test_android_wrapper_is_generated_only_from_pinned_sdk_template(self):
        self.assertIn('flutter create --platforms=android --project-name mmm_wrapper', self.script)
        self.assertIn('gradle-wrapper.jar', self.script)
        self.assertIn('chmod +x "$wrapper"', self.script)
        self.assertIn('flutter build apk --debug', self.script)

    def test_platform_builds_fail_closed_when_toolchains_are_missing(self):
        self.assertIn('Android build requested but ANDROID_SDK_ROOT/ANDROID_HOME', self.script)
        self.assertIn('iOS simulator build requires macOS and Xcode', self.script)
        self.assertIn('iOS simulator build requires CocoaPods', self.script)
        self.assertIn('flutter build ios --simulator --no-codesign', self.script)

    def test_ci_runs_shared_validation_script_on_both_platforms(self):
        self.assertIn('./scripts/verify_flutter.sh --android', self.workflow)
        self.assertIn('./scripts/verify_flutter.sh --ios', self.workflow)
        self.assertIn('flutter-version-file: .flutter-version', self.workflow)
        self.assertIn('build/app/outputs/flutter-apk/app-debug.apk', self.workflow)
        self.assertIn('build/ios/iphonesimulator/Runner.app', self.workflow)

    def test_android_preflight_is_explicitly_read_only(self):
        self.assertIn('Read-only Android build and notification configuration preflight', self.preflight)
        self.assertIn('This is a read-only preflight', self.preflight)


if __name__ == "__main__":
    unittest.main()
