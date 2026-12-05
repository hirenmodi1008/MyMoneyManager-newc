import importlib.util
from pathlib import Path
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "tooling/generate_native_scaffolding.py"
SPEC = importlib.util.spec_from_file_location("native_generator", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class NativeGeneratorTests(unittest.TestCase):
    def test_copy_missing_files_preserves_existing_native_files(self):
        with tempfile.TemporaryDirectory() as temporary:
            base = Path(temporary)
            generated = base / "generated"
            destination = base / "project"
            (generated / "Runner").mkdir(parents=True)
            (destination / "Runner").mkdir(parents=True)
            (generated / "Runner/Info.plist").write_text("generated")
            (generated / "Runner/AppDelegate.swift").write_text("generated delegate")
            (destination / "Runner/Info.plist").write_text("custom")
            copied = MODULE.copy_missing_files(generated, destination)
            self.assertEqual((destination / "Runner/Info.plist").read_text(), "custom")
            self.assertEqual((destination / "Runner/AppDelegate.swift").read_text(), "generated delegate")
            self.assertEqual([p.as_posix() for p in copied], ["Runner/AppDelegate.swift"])

    def test_android_identity_normalization(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            gradle = root / "android/app/build.gradle.kts"
            gradle.parent.mkdir(parents=True)
            gradle.write_text('android {\n namespace = "com.example.app"\n defaultConfig {\n applicationId = "com.example.app"\n }\n}')
            MODULE.normalize_android_identity(root)
            result = gradle.read_text()
            self.assertIn(f'namespace = "{MODULE.APP_ID}"', result)
            self.assertIn(f'applicationId = "{MODULE.APP_ID}"', result)

    def test_ios_identity_normalization(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            pbxproj = root / "ios/Runner.xcodeproj/project.pbxproj"
            pbxproj.parent.mkdir(parents=True)
            pbxproj.write_text('PRODUCT_BUNDLE_IDENTIFIER = com.example.app;\nPRODUCT_BUNDLE_IDENTIFIER = com.example.app;')
            MODULE.normalize_ios_identity(root)
            result = pbxproj.read_text()
            self.assertEqual(result.count(MODULE.APP_ID), 2)

    def test_generated_main_activity_is_rehomed_with_selected_package(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            generated = root / "generated/android/app/src/main/kotlin/com/example/app/MainActivity.kt"
            generated.parent.mkdir(parents=True)
            generated.write_text("package com.example.app\n\nclass MainActivity")
            project = root / "project"
            self.assertTrue(MODULE.install_main_activity(root / "generated/android", project))
            target = project / MODULE.MAIN_ACTIVITY_RELATIVE
            self.assertIn(f"package {MODULE.APP_ID}", target.read_text())
            self.assertFalse((project / "android/app/src/main/kotlin/com/example/app/MainActivity.kt").exists())

    def test_existing_main_activity_is_never_overwritten(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            generated = root / "generated/android/app/src/main/kotlin/com/example/app/MainActivity.kt"
            generated.parent.mkdir(parents=True)
            generated.write_text("package com.example.app")
            project = root / "project"
            target = project / MODULE.MAIN_ACTIVITY_RELATIVE
            target.parent.mkdir(parents=True)
            target.write_text("custom MainActivity")
            self.assertFalse(MODULE.install_main_activity(root / "generated/android", project))
            self.assertEqual(target.read_text(), "custom MainActivity")


if __name__ == "__main__":
    unittest.main()
