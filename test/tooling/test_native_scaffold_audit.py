import importlib.util
from pathlib import Path
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "tooling" / "native_scaffold_audit.py"
SPEC = importlib.util.spec_from_file_location("native_scaffold_audit", SCRIPT)
AUDIT = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(AUDIT)


class NativeScaffoldAuditTests(unittest.TestCase):
    def test_audit_is_read_only_and_reports_missing_native_files(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            result = AUDIT.audit(root)
            self.assertGreater(result["missing_file_count"], 0)
            self.assertFalse(result["ready_for_android_build"])
            self.assertFalse(result["ready_for_ios_build"])
            self.assertEqual(list(root.iterdir()), [])

    def test_required_android_and_ios_file_sets_are_explicit(self):
        self.assertIn("android/gradlew", AUDIT.REQUIRED_FILES["android"])
        self.assertIn("android/gradle/wrapper/gradle-wrapper.jar", AUDIT.REQUIRED_FILES["android"])
        self.assertIn("ios/Runner.xcodeproj/project.pbxproj", AUDIT.REQUIRED_FILES["ios"])
        self.assertIn("ios/Podfile", AUDIT.REQUIRED_FILES["ios"])

    def test_selected_development_identifier_is_consistent(self):
        self.assertEqual(AUDIT.APP_ID, "com.hirenmodi1008.mymoneymanager")

    def test_current_project_reports_missing_xcode_project_and_wrapper(self):
        root = SCRIPT.parents[1]
        result = AUDIT.audit(root)
        missing_android = result["missing_files"]["android"]
        missing_ios = result["missing_files"]["ios"]
        self.assertIn("android/gradle/wrapper/gradle-wrapper.jar", missing_android)
        self.assertIn("android/gradlew", missing_android)
        self.assertIn("ios/Runner.xcodeproj/project.pbxproj", missing_ios)
        self.assertNotIn("ios/Podfile", missing_ios)


    def test_ios_support_resources_are_present_and_reference_flutter(self):
        root = SCRIPT.parents[1]
        self.assertTrue((root / "ios/Podfile").is_file())
        self.assertIn("flutter_install_all_ios_pods", (root / "ios/Podfile").read_text())
        self.assertTrue((root / "ios/Flutter/AppFrameworkInfo.plist").is_file())
        self.assertTrue((root / "ios/Runner/Base.lproj/Main.storyboard").is_file())
        self.assertTrue((root / "ios/Runner/Base.lproj/LaunchScreen.storyboard").is_file())


if __name__ == "__main__":
    unittest.main()
