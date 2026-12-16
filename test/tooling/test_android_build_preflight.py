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
    def test_reads_ndk_version_from_selected_flutter_sdk_source(self):
        with tempfile.TemporaryDirectory() as temporary:
            sdk = Path(temporary) / "flutter-sdk"
            executable = sdk / "bin/flutter"
            executable.parent.mkdir(parents=True)
            executable.write_text("#!/bin/sh")
            extension = sdk / "packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt"
            extension.parent.mkdir(parents=True)
            extension.write_text('open class FlutterExtension { val ndkVersion: String = "28.2.13676358" }')
            with patch.object(MODULE.shutil, "which", return_value=str(executable)):
                self.assertEqual(MODULE.flutter_ndk_version(), "28.2.13676358")

    def test_ios_scaffold_preserves_existing_native_runner_sources(self):
        verify_script = (Path(__file__).resolve().parents[2] / "scripts/verify_flutter.sh").read_text()
        ios_builder = verify_script[verify_script.index("build_ios()"):]
        self.assertIn('cp -R "$ROOT_DIR/ios/Runner" "$scaffold_backup/Runner"', ios_builder)
        self.assertIn('cp -R "$scaffold_backup/Runner/." "$ROOT_DIR/ios/Runner/"', ios_builder)
        self.assertIn('cp "$ROOT_DIR/ios/Podfile" "$scaffold_backup/Podfile"', ios_builder)
        self.assertIn('restore_ios_scaffold_inputs', ios_builder)
        self.assertIn('Flutter iOS scaffold generation failed; tracked iOS files were restored.', ios_builder)

    def test_detects_missing_android_toolchain(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            with patch.object(MODULE, "command_available", return_value=False):
                with patch.dict(MODULE.os.environ, {}, clear=True):
                    result = MODULE.inspect(root)
        self.assertFalse(result["ready_for_android_build"])
        self.assertFalse(next(x for x in result["checks"] if x["name"] == "Flutter CLI available")["passed"])
        self.assertFalse(next(x for x in result["checks"] if x["name"] == "Android compile SDK 36 installed")["passed"])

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
            (sdk / "platforms/android-36").mkdir(parents=True)
            (sdk / "cmake/3.22.1").mkdir(parents=True)
            (sdk / "ndk/28.2.13676358").mkdir(parents=True)
            with patch.object(MODULE, "command_available", return_value=True):
                with patch.object(MODULE, "flutter_ndk_version", return_value="28.2.13676358"):
                    with patch.dict(MODULE.os.environ, {"ANDROID_HOME": str(sdk)}, clear=True):
                        result = MODULE.inspect(root)
        self.assertTrue(result["ready_for_android_build"], result)

    def test_rejects_installed_ndk_that_differs_from_flutter_sdk_requirement(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            sdk = root / "android-sdk"
            (sdk / "ndk/27.0.12077973").mkdir(parents=True)
            with patch.object(MODULE, "flutter_ndk_version", return_value="28.2.13676358"):
                with patch.dict(MODULE.os.environ, {"ANDROID_HOME": str(sdk)}, clear=True):
                    result = MODULE.inspect(root)
        check = next(x for x in result["checks"] if x["name"] == "Flutter-required Android NDK installed")
        self.assertFalse(check["passed"])


    def test_android_build_script_runs_read_only_preflight_before_gradle_tests(self):
        verify_script = (Path(__file__).resolve().parents[2] / "scripts/verify_flutter.sh").read_text()
        wrapper = verify_script.index("  ensure_android_wrapper\\n", verify_script.index("build_android()"))
        preflight = verify_script.index('python3 "$ROOT_DIR/tooling/android_build_preflight.py" --root "$ROOT_DIR"')
        gradle_tests = verify_script.index("./gradlew :app:testDebugUnitTest --no-daemon")
        apk_build = verify_script.index("flutter build apk --debug")
        self.assertLess(wrapper, preflight)
        self.assertLess(preflight, gradle_tests)
        self.assertLess(gradle_tests, apk_build)

    def test_android_wrapper_repair_restores_properties_too(self):
        verify_script = (Path(__file__).resolve().parents[2] / "scripts/verify_flutter.sh").read_text()
        wrapper_guard = verify_script[verify_script.index("ensure_android_wrapper()"):verify_script.index("\nbuild_android()")]
        self.assertIn('local wrapper_properties="$ROOT_DIR/android/gradle/wrapper/gradle-wrapper.properties"', wrapper_guard)
        self.assertIn('[ -f "$wrapper_properties" ]', wrapper_guard)
        self.assertIn('cp "$temp_dir/wrapper_project/android/gradle/wrapper/gradle-wrapper.properties" "$wrapper_properties"', wrapper_guard)

    def test_json_report_contains_check_counts(self):
        with tempfile.TemporaryDirectory() as temporary:
            with patch.object(MODULE, "command_available", return_value=False):
                with patch.dict(MODULE.os.environ, {}, clear=True):
                    result = MODULE.inspect(Path(temporary))
        self.assertEqual(result["check_count"], len(result["checks"]))
        self.assertEqual(result["passed_count"] + result["failed_count"], result["check_count"])


if __name__ == "__main__":
    unittest.main()
