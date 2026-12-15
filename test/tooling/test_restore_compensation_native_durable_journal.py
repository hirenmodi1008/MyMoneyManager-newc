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
        self.assertIn("FileOutputStream(lockFd).use", lock_section)
        self.assertIn("Os.fstat(lockStream.fd)", lock_section)
        self.assertIn("(lockStat.st_mode and OsConstants.S_IFMT) != OsConstants.S_IFREG", lock_section)
        self.assertNotIn("Os.close(lockFd)", lock_section)
        self.assertIn("lockStream.channel.lock()", lock_section)
        self.assertLess(lock_section.index("FileOutputStream(lockFd).use"), lock_section.index("Os.fstat(lockStream.fd)"))

    def test_ios_journal_lock_validates_open_descriptor_as_regular_file(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        start = source.index("private func withJournalLock")
        end = source.index("private func appendDurablyJournalBytes", start)
        lock_section = source[start:end]
        self.assertIn("O_CREAT | O_RDWR | O_NOFOLLOW", lock_section)
        self.assertIn("fstat(lockFD, &openedLockInfo)", lock_section)
        self.assertIn("(openedLockInfo.st_mode & S_IFMT) == S_IFREG", lock_section)
        self.assertIn("flock(lockFD, LOCK_EX)", lock_section)

    def test_ios_write_all_handles_short_writes_eintr_and_zero_write(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        coordinator = source[source.index("struct RestoreDurableJournalWriteCoordinator"):source.index("// END RESTORE JOURNAL WRITE COORDINATOR")]
        self.assertIn("while offset < data.count", coordinator)
        self.assertIn("if errno == EINTR { continue }", coordinator)
        self.assertIn("if written == 0 || written > data.count - offset", coordinator)
        self.assertIn("offset += written", coordinator)

    def test_ios_append_orders_complete_write_file_sync_then_directory_sync(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        adapter_start = source.index("private func appendDurablyJournalBytes")
        adapter_end = source.index("private func syncStagedFile", adapter_start)
        adapter = source[adapter_start:adapter_end]
        coordinator = source[source.index("struct RestoreDurableJournalWriteCoordinator"):source.index("// END RESTORE JOURNAL WRITE COORDINATOR")]
        self.assertIn("RestoreDurableJournalWriteCoordinator.append(", adapter)
        self.assertIn("Darwin.write(fd, pointer, count)", adapter)
        self.assertIn("fsync(fd)", adapter)
        self.assertIn("try syncDirectory(directory)", adapter)
        self.assertLess(coordinator.index("while offset < data.count"), coordinator.index("try syncFile()"))
        self.assertLess(coordinator.index("try syncFile()"), coordinator.index("try syncParentDirectory()"))

    def test_android_append_orders_write_file_sync_then_directory_sync(self):
        source = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        coordinator = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/DurableJournalWriteCoordinator.kt").read_text()
        adapter_start = source.index("private inner class AndroidJournalWriteOperations")
        adapter_end = source.index("private inner class AndroidPromotionFileOperations", adapter_start)
        adapter = source[adapter_start:adapter_end]
        self.assertIn("DurableJournalWriteCoordinator(", source)
        self.assertIn("AndroidJournalWriteOperations(output.fd, directory)", source)
        self.assertIn("Os.write(fd, bytes, offset, length)", adapter)
        self.assertIn("Os.fsync(fd)", adapter)
        self.assertIn("syncDirectory(directory)", adapter)
        self.assertLess(coordinator.index("operations.write("), coordinator.index("operations.syncFile()"))
        self.assertLess(coordinator.index("operations.syncFile()"), coordinator.index("operations.syncParentDirectory()"))

    def test_android_append_validates_opened_descriptor_identity(self):
        source = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        start = source.index("private fun appendDurableJournal")
        end = source.index("private fun readDurableJournal", start)
        section = source[start:end]
        self.assertIn("Os.lstat(journal.path)", section)
        self.assertIn("Os.fstat(fd)", section)
        self.assertIn("openedStat.st_dev != journalStat.st_dev", section)
        self.assertIn("openedStat.st_ino != journalStat.st_ino", section)
        self.assertIn("Opened transaction journal changed identity", section)

    def test_android_append_closes_descriptor_when_identity_validation_fails(self):
        source = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        start = source.index("private fun appendDurableJournal")
        end = source.index("private fun readDurableJournal", start)
        section = source[start:end]
        self.assertLess(section.index("FileOutputStream(fd).use"), section.index("Os.fstat(output.fd)"))
        self.assertIn("output.fd.sync()", section)
        self.assertNotIn("Os.fstat(fd)", section)

    def test_ios_append_validates_opened_descriptor_identity(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        start = source.index("private func appendDurableJournal")
        end = source.index("private func readDurableJournal", start)
        section = source[start:end]
        self.assertIn("lstat(url.path, &info)", section)
        self.assertIn("fstat(fd, &openedInfo)", section)
        self.assertIn("openedInfo.st_dev == info.st_dev", section)
        self.assertIn("openedInfo.st_ino == info.st_ino", section)
        self.assertIn("Opened transaction journal changed identity", section)

    def test_append_failure_paths_do_not_truncate_or_delete_journal(self):
        android = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        ios = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        android_start = android.index("private fun appendDurableJournal")
        android_end = android.index("private fun readDurableJournal", android_start)
        ios_start = ios.index("private func appendDurableJournal")
        ios_end = ios.index("private func readDurableJournal", ios_start)
        android_append = android[android_start:android_end]
        ios_append = ios[ios_start:ios_end]
        for section in (android_append, ios_append):
            self.assertNotIn("O_TRUNC", section)
            self.assertNotIn("unlink(", section)
            self.assertNotIn("delete(", section)
        self.assertIn("catch (error: Exception)", android_append)
        self.assertIn("throw error", android_append)
        self.assertIn("try writeAll(data, to: fd)", ios_append)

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


    def test_android_journal_read_validates_opened_descriptor_identity(self):
        source = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        start = source.index("private fun readJournalBytesNoFollow")
        end = source.index("private fun appendDurableJournal", start)
        section = source[start:end]
        self.assertIn("Os.lstat(journal.path)", section)
        self.assertIn("FileInputStream(fd).use", section)
        self.assertIn("Os.fstat(input.fd)", section)
        self.assertIn("openedStat.st_dev != pathStat.st_dev", section)
        self.assertIn("openedStat.st_ino != pathStat.st_ino", section)

    def test_ios_append_read_descriptor_identity_and_deferred_close(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        start = source.index("private func appendDurableJournal")
        end = source.index("private func readDurableJournal", start)
        section = source[start:end]
        self.assertIn("defer { close(readFD) }", section)
        self.assertIn("fstat(readFD, &openedReadInfo)", section)
        self.assertIn("openedReadInfo.st_dev == info.st_dev", section)
        self.assertIn("openedReadInfo.st_ino == info.st_ino", section)
        self.assertNotIn("close(readFD)", section.replace("defer { close(readFD) }", ""))


    def test_ios_journal_read_validates_opened_descriptor_identity(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        start = source.index("private func readDurableJournal")
        end = source.index("override func application(", start)
        section = source[start:end]
        self.assertIn("lstat(url.path, &info)", section)
        self.assertIn("fstat(fd, &openedInfo)", section)
        self.assertIn("openedInfo.st_dev == info.st_dev", section)
        self.assertIn("openedInfo.st_ino == info.st_ino", section)
        self.assertIn("defer { close(fd) }", section)


    def test_android_promotion_pins_and_rechecks_source_and_destination_identity(self):
        source = (ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt").read_text()
        start = source.index("private fun promoteStagedFile")
        end = source.index("private fun syncStagedFile", start)
        section = source[start:end]
        self.assertIn("Os.open(", section)
        self.assertIn("OsConstants.O_NOFOLLOW", section)
        self.assertIn("Os.fstat(input.fd)", section)
        self.assertIn("openedStat.st_dev != sourceStat.st_dev", section)
        self.assertIn("Os.link(source.path, destination.path)", section)
        self.assertIn("destinationStat.st_ino != openedStat.st_ino", section)
        self.assertIn("currentSourceStat.st_ino != openedStat.st_ino", section)
        self.assertLess(section.index("syncDirectory(directory)"), section.index("source.delete()"))

    def test_ios_promotion_pins_and_rechecks_source_and_destination_identity(self):
        source = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        start = source.index("private func promoteStagedFile")
        end = source.index("private func validJournalName", start)
        section = source[start:end]
        self.assertIn("open(source.path, O_RDONLY | O_NOFOLLOW)", section)
        self.assertIn("fstat(sourceFD, &openedSourceInfo)", section)
        self.assertIn("currentSourceInfo.st_ino == openedSourceInfo.st_ino", section)
        self.assertIn("renamex_np(sourcePath, destinationPath, UInt32(RENAME_EXCL))", section)
        self.assertIn("promotedInfo.st_ino == openedSourceInfo.st_ino", section)
        self.assertIn("syncDirectory(directory)", section)


if __name__ == "__main__":
    unittest.main()
