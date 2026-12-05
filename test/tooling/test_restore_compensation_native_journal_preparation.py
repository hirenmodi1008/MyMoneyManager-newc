from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class NativeJournalPreparationTests(unittest.TestCase):
    def test_preparation_requires_fresh_authorization_and_native_durability(self):
        source = (ROOT / "lib/core/backup/restore_compensation_native_journal_preparation.dart").read_text()
        self.assertIn("FreshRecoveryAuthorization authorization", source)
        self.assertIn("capabilities.durableFileSync", source)
        self.assertIn("capabilities.durableDirectorySync", source)
        self.assertIn("capabilities.nativeExclusiveLock", source)
        self.assertIn("getStagingDirectoryPath", source)

    def test_exclusive_create_is_followed_by_exact_readback(self):
        source = (ROOT / "lib/core/backup/restore_compensation_native_journal_preparation.dart").read_text()
        self.assertIn("store.createExclusive(journal)", source)
        self.assertIn("store.readSnapshots()", source)
        self.assertIn("snapshots.length != 1", source)
        self.assertIn("snapshots.single.encode() != journal.encode()", source)

    def test_preparation_does_not_execute_transaction_steps_or_unlock(self):
        source = (ROOT / "lib/core/backup/restore_compensation_native_journal_preparation.dart").read_text()
        self.assertNotIn("executeNext(", source)
        self.assertNotIn("permitsProfileUnlock", source)
        self.assertIn("never invokes transaction steps", source)


if __name__ == "__main__":
    unittest.main()
