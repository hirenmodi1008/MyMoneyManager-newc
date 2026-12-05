import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/backup_restore_crash_recovery.dart"
DART_TEST = ROOT / "test/core/backup/backup_restore_commit_journal_discovery_test.dart"


class RestoreJournalRootDirectorySafetyTests(unittest.TestCase):
    def test_staging_and_documents_roots_are_checked_without_following_links(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("stagingRoot.path,\n      followLinks: false,", source)
        self.assertIn("documentsDirectory.path,\n      followLinks: false,", source)
        self.assertIn("Restore staging root must be a real directory", source)
        self.assertIn("Documents directory must be a real directory", source)

    def test_scan_results_are_sorted_for_deterministic_review(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("items.sort((a, b) => (a.journalPath ?? '').compareTo", source)

    def test_dart_tests_cover_linked_roots_file_root_and_stable_order(self):
        source = DART_TEST.read_text(encoding="utf-8")
        for phrase in (
            "rejects a symbolic link used as the staging root",
            "rejects a regular file used as the staging root",
            "rejects a symbolic link used as the documents directory",
            "returns multiple recovery journals in stable path order",
        ):
            self.assertIn(phrase, source)


if __name__ == "__main__":
    unittest.main()
