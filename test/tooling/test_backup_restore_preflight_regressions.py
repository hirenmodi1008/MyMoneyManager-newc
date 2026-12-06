import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DART_TEST = ROOT / "test/core/backup/backup_restore_commit_live_authentication_test.dart"
COORDINATOR = ROOT / "lib/core/backup/backup_restore_commit_coordinator.dart"


class BackupRestorePreflightRegressionTests(unittest.TestCase):
    def test_live_table_count_mismatch_rolls_back_both_generations(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("live table-count mismatch rolls back database and receipt generation", source)
        self.assertIn("'accounts': 999", source)
        self.assertIn("old.enc').exists()", source)
        self.assertIn("receipt.enc').exists()", source)

    def test_wrong_profile_report_is_rejected_before_live_mutation(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("wrong-profile verification report is rejected before live files change", source)
        coordinator = COORDINATOR.read_text(encoding="utf-8")
        self.assertIn("verifiedReport.profileId != profileId", coordinator)
        self.assertIn("Restore verification report is incomplete or belongs to another profile.", coordinator)

    def test_invalid_key_length_is_rejected_in_preflight(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("invalid key length is rejected before preserving or replacing live data", source)
        coordinator = COORDINATOR.read_text(encoding="utf-8")
        self.assertIn("databaseKey.length != 32", coordinator)
        self.assertIn("receiptKey.length != 32", coordinator)

    def test_live_authentication_compares_attachment_and_table_counts(self):
        coordinator = COORDINATOR.read_text(encoding="utf-8")
        self.assertIn("liveReport.attachmentCount != verifiedReport.attachmentCount", coordinator)
        self.assertIn("_sameCounts(liveReport.tableCounts, verifiedReport.tableCounts)", coordinator)


if __name__ == "__main__":
    unittest.main()
