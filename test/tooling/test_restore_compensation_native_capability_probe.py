from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class NativeCapabilityProbeSourceTests(unittest.TestCase):
    def test_android_uses_no_replace_hard_link_and_directory_sync(self):
        source = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        self.assertIn('Os.link(source.path, destination.path)', source)
        self.assertIn('Os.fsync(fd)', source)
        self.assertIn('Os.unlink(source.path)', source)
        self.assertIn('"atomicNoReplaceRename" to false', source)
        self.assertIn('"durableFileSync" to true', source)
        self.assertIn('"durableDirectorySync" to true', source)
        self.assertIn('noBackupFilesDir', source)

    def test_ios_uses_exclusive_rename_and_sync(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        self.assertIn('renamex_np(sourcePath, destinationPath, UInt32(RENAME_EXCL))', source)
        self.assertIn('fsync(sourceFD)', source)
        self.assertIn('fsync(fd)', source)
        self.assertIn('"atomicNoReplaceRename": true', source)
        self.assertIn('"durableFileSync": true', source)
        self.assertIn('"durableDirectorySync": true', source)
        self.assertIn('applicationSupportDirectory', source)

    def test_dart_probe_validates_generated_names_and_fails_closed(self):
        source = (ROOT / "lib/core/backup/restore_compensation_native_capabilities.dart").read_text()
        self.assertIn("map[key] == true", source)
        self.assertIn("on PlatformException", source)
        self.assertIn("on MissingPluginException", source)
        self.assertIn("RestoreFilesystemCapabilities.unsupported", source)
        self.assertIn("promoteStagedFileNoReplace", source)
        self.assertIn("permitsDurableNoReplaceRename", source)

    def test_native_operations_are_confined_to_private_staging(self):
        android = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        ios = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        self.assertIn('safeChild(directory, sourceName, ".stage")', android)
        self.assertIn('safeChild(directory, destinationName, ".ready")', android)
        self.assertIn('validChild(sourceName, suffix: ".stage"', ios)
        self.assertIn('validChild(destinationName, suffix: ".ready"', ios)


    def test_android_and_ios_have_read_only_recovery_inspection(self):
        android = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        ios = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        dart = (ROOT / "lib/core/backup/restore_compensation_native_capabilities.dart").read_text()
        self.assertIn("inspectStagedPromotion", android)
        self.assertIn("Os.lstat(file.path)", android)
        self.assertIn("inspectStagedPromotion", ios)
        self.assertIn("lstat(url.path", ios)
        self.assertIn("inspectStagedPromotion", dart)
        self.assertIn("StagedPromotionRecoveryState.sourceAndDestination", dart)
        self.assertIn("requiresManualReview => true", dart)
        self.assertNotIn("delete(", dart)
        self.assertNotIn("rename(", dart)

    def test_no_user_supplied_absolute_path_is_accepted(self):
        dart = (ROOT / "lib/core/backup/restore_compensation_native_capabilities.dart").read_text()
        self.assertNotIn("sourcePath", dart)
        self.assertNotIn("destinationPath", dart)


if __name__ == "__main__":
    unittest.main()
