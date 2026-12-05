import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DART_TEST = ROOT / "test/core/backup/backup_restore_commit_live_authentication_test.dart"
COORDINATOR = ROOT / "lib/core/backup/backup_restore_commit_coordinator.dart"


class BackupRestoreReceiptStagingSafetyTests(unittest.TestCase):
    def test_missing_receipt_directory_is_preflight_rejected(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("missing staged receipts are rejected before live files change", source)
        coordinator = COORDINATOR.read_text(encoding="utf-8")
        self.assertIn("verifiedReport.attachmentCount > 0 && !await stagedReceipts.exists()", coordinator)

    def test_symbolic_link_receipt_is_rejected_and_external_target_preserved(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("symbolic link in staged receipts is rejected and old receipts restored", source)
        self.assertIn(".create(externalFile.path)", source)
        self.assertIn("await externalFile.readAsBytes(), [8, 8, 8]", source)

    def test_copy_directory_rejects_links_before_copying_files(self):
        coordinator = COORDINATOR.read_text(encoding="utf-8")
        self.assertIn("if (entity is Link)", coordinator)
        self.assertIn("Symbolic links are not allowed in restore receipts.", coordinator)


if __name__ == "__main__":
    unittest.main()
