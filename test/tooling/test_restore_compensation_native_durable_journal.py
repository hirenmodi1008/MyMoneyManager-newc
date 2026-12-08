from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class NativeDurableJournalTests(unittest.TestCase):
    def test_android_uses_exclusive_create_append_fsync_and_directory_fsync(self):
        source = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        self.assertIn("OsConstants.O_CREAT or OsConstants.O_EXCL", source)
        self.assertIn("OsConstants.O_APPEND", source)
        self.assertIn("output.fd.sync()", source)
        self.assertIn("syncDirectory(directory)", source)
        self.assertIn("lockStream.channel.lock()", source)
        self.assertIn("expectedPreviousSnapshot", source)
        self.assertIn("readJournalBytesNoFollow", source)
        self.assertIn("OsConstants.O_NOFOLLOW", source)

    def test_ios_uses_exclusive_create_append_fsync_and_flock(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        self.assertIn("O_CREAT | O_EXCL | O_NOFOLLOW", source)
        self.assertIn("O_WRONLY | O_APPEND | O_NOFOLLOW", source)
        self.assertIn("fsync(fd)", source)
        self.assertIn("flock(lockFD, LOCK_EX)", source)
        self.assertIn("expectedPreviousSnapshot", source)
        self.assertIn("syncDirectory(try restoreStagingDirectory())", source)

    def test_android_journal_lock_validates_open_descriptor_as_regular_file(self):
        source = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        lock_section = source[source.index("private fun withJournalLock"):source.index("private fun createDurableJournal")]
        self.assertIn("OsConstants.O_CREAT or OsConstants.O_RDWR or OsConstants.O_NOFOLLOW", lock_section)
        self.assertIn("Os.fstat(lockFd)", lock_section)
        self.assertIn("(lockStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG", lock_section)
        self.assertIn("Os.close(lockFd)", lock_section)
        self.assertIn("lockStream.channel.lock()", lock_section)

    def test_ios_journal_lock_validates_open_descriptor_as_regular_file(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        lock_section = source[source.index("private func withJournalLock"):source.index("private func writeAll")]
        self.assertIn("O_CREAT | O_RDWR | O_NOFOLLOW", lock_section)
        self.assertIn("fstat(lockFD, &lockInfo)", lock_section)
        self.assertIn("(lockInfo.st_mode & S_IFMT) == S_IFREG", lock_section)
        self.assertIn("flock(lockFD, LOCK_EX)", lock_section)

    def test_dart_store_uses_native_channel_and_rejects_partial_records(self):
        source = (ROOT / "lib/core/backup/restore_compensation_native_capabilities.dart").read_text()
        self.assertIn("NativeDurableCompensationTransactionJournalStore", source)
        self.assertIn("createDurableTransactionJournal", source)
        self.assertIn("appendDurableTransactionJournal", source)
        self.assertIn("expectedPreviousSnapshot", source)
        self.assertIn("readDurableTransactionJournal", source)
        self.assertIn("partial final record", source.lower())

    def test_android_hard_link_promotion_does_not_claim_atomic_rename(self):
        source = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        self.assertIn("Os.link(source.path, destination.path)", source)
        self.assertIn('"atomicNoReplaceRename" to false', source)

    def test_ios_exclusive_rename_capability_matches_renamex_np(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        self.assertIn("renamex_np(sourcePath, destinationPath, UInt32(RENAME_EXCL))", source)
        self.assertIn('"atomicNoReplaceRename": true', source)

    def test_execution_approval_still_fails_closed_until_production_wiring(self):
        source = (ROOT / "lib/core/backup/restore_compensation_rollback_readiness_verifier.dart").read_text()
        self.assertIn("journalDurablyPersisted: false", source)

    def test_native_capability_reports_lock_support(self):
        android = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        ios = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        self.assertIn('"nativeExclusiveLock" to true', android)
        self.assertIn('"nativeExclusiveLock": true', ios)


if __name__ == "__main__":
    unittest.main()
