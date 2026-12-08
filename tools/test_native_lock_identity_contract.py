from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
ANDROID = ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt"
ANDROID_PROMOTION = ROOT / "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/StagedPromotionCoordinator.kt"
IOS = ROOT / "ios/Runner/AppDelegate.swift"


class NativeLockIdentityContractTests(unittest.TestCase):
    def test_android_journal_lock_binds_descriptor_to_path_before_and_after_lock(self):
        source = ANDROID.read_text(encoding="utf-8")
        start = source.index("private fun withJournalLock")
        end = source.index("private fun createDurableJournal", start)
        block = source[start:end]
        self.assertIn("Os.fstat(lockStream.fd)", block)
        self.assertGreaterEqual(block.count("Os.lstat(lock.path)"), 2)
        self.assertIn("currentPathStat.st_dev != openedStat.st_dev", block)
        self.assertIn("lockedPathStat.st_ino != openedStat.st_ino", block)

    def test_android_profile_lock_binds_descriptor_to_path(self):
        source = ANDROID.read_text(encoding="utf-8")
        start = source.index("private fun acquireProfileTransactionLock")
        end = source.index("private fun releaseProfileTransactionLock", start)
        block = source[start:end]
        self.assertIn("Os.fstat(lockFd)", block)
        self.assertIn("Os.lstat(lockFile.path)", block)
        self.assertIn("pathStat.st_dev != lockStat.st_dev", block)
        self.assertIn("pathStat.st_ino != lockStat.st_ino", block)
        self.assertIn("lockedPathStat.st_ino != lockStat.st_ino", block)

    def test_ios_journal_lock_binds_descriptor_to_path_before_and_after_lock(self):
        source = IOS.read_text(encoding="utf-8")
        start = source.index("private func withJournalLock")
        end = source.index("private func appendDurablyJournalBytes", start)
        block = source[start:end]
        self.assertIn("fstat(lockFD, &openedLockInfo)", block)
        self.assertGreaterEqual(block.count("lstat(lockURL.path"), 2)
        self.assertIn("currentPathInfo.st_dev == openedLockInfo.st_dev", block)
        self.assertIn("lockedPathInfo.st_ino == openedLockInfo.st_ino", block)

    def test_ios_profile_lock_binds_descriptor_to_path(self):
        source = IOS.read_text(encoding="utf-8")
        start = source.index("private func acquireProfileReceiptsTransactionLock")
        end = source.index("private func releaseProfileReceiptsTransactionLock", start)
        block = source[start:end]
        self.assertIn("fstat(fd, &openedLockInfo)", block)
        self.assertIn("lstat(lockURL.path, &currentLockPathInfo)", block)
        self.assertIn("currentLockPathInfo.st_dev == openedLockInfo.st_dev", block)
        self.assertIn("currentLockPathInfo.st_ino == openedLockInfo.st_ino", block)
        self.assertIn("lstat(lockURL.path, &lockedPathInfo)", block)
        self.assertIn("lockedPathInfo.st_ino == openedLockInfo.st_ino", block)

    def test_android_staged_file_sync_binds_open_descriptor_to_path(self):
        source = ANDROID.read_text(encoding="utf-8")
        start = source.index("private fun syncStagedFile")
        end = source.index("private data class ReceiptTreeSyncStats", start)
        block = source[start:end]
        self.assertIn("Os.lstat(file.path)", block)
        self.assertIn("Os.fstat(input.fd)", block)
        self.assertIn("openedStat.st_dev != pathStat.st_dev", block)
        self.assertIn("openedStat.st_ino != pathStat.st_ino", block)
        self.assertLess(block.index("Os.fstat(input.fd)"), block.index("input.fd.sync()"))

    def test_ios_staged_file_sync_binds_open_descriptor_to_path(self):
        source = IOS.read_text(encoding="utf-8")
        start = source.index("private func syncStagedFile")
        end = source.index("private func syncReceiptTreeEntry", start)
        block = source[start:end]
        self.assertIn("lstat(url.path", block)
        self.assertIn("fstat(fd, &openedInfo)", block)
        self.assertIn("openedInfo.st_dev == info.st_dev", block)
        self.assertIn("openedInfo.st_ino == info.st_ino", block)
        self.assertLess(block.index("fstat(fd, &openedInfo)"), block.index("fsync(fd)"))

    def test_android_promotion_adapter_is_wired_to_durable_coordinator(self):
        activity = ANDROID.read_text(encoding="utf-8")
        adapter_start = activity.index("private inner class AndroidPromotionFileOperations")
        adapter_end = activity.index("private fun promoteStagedFile", adapter_start)
        adapter = activity[adapter_start:adapter_end]
        promote_start = adapter_end
        promote_end = activity.index("private fun syncStagedFile", promote_start)
        promote = activity[promote_start:promote_end]
        coordinator = ANDROID_PROMOTION.read_text(encoding="utf-8")

        self.assertIn("StagedPromotionCoordinator(AndroidPromotionFileOperations()).promote(", promote)
        self.assertIn("Os.fstat(input.fd)", adapter)
        self.assertIn("Os.link(sourcePath, destinationPath)", adapter)
        self.assertIn("Os.remove(path)", adapter)
        self.assertIn("this@MainActivity.syncDirectory(File(directoryPath))", adapter)
        sequence = [
            "operations.inspectRegularFile(sourcePath)",
            "operations.openAndSyncRegularFile(sourcePath)",
            "operations.createExclusiveLink(sourcePath, destinationPath)",
            "operations.inspectRegularFile(destinationPath)",
            "operations.syncDirectory(directoryPath)",
            "operations.unlinkIfIdentityMatches(sourcePath, openedSource)",
            "operations.syncDirectory(directoryPath)",
        ]
        positions = []
        cursor = 0
        for operation in sequence:
            position = coordinator.index(operation, cursor)
            positions.append(position)
            cursor = position + len(operation)
        self.assertEqual(positions, sorted(positions))
        self.assertIn("check(current == expected)", adapter)

    def test_ios_promotion_uses_exclusive_rename_and_verifies_promoted_inode(self):
        source = IOS.read_text(encoding="utf-8")
        start = source.index("private func promoteStagedFile")
        end = source.index("private func validJournalName", start)
        block = source[start:end]
        operations = [
            "fsync(sourceFD)",
            "renamex_np(sourcePath, destinationPath, UInt32(RENAME_EXCL))",
            "lstat(destination.path, &promotedInfo)",
            "syncDirectory(directory)",
        ]
        positions = [block.index(operation) for operation in operations]
        self.assertEqual(positions, sorted(positions))
        self.assertIn("openedSourceInfo.st_ino == sourceInfo.st_ino", block)
        self.assertIn("promotedInfo.st_ino == openedSourceInfo.st_ino", block)
        self.assertNotIn("Os.link", block)


if __name__ == "__main__":
    unittest.main()
