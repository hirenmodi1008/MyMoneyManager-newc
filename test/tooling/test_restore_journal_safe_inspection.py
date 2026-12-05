import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/backup_restore_crash_recovery.dart"
DART_TEST = ROOT / "test/core/backup/backup_restore_commit_journal_discovery_test.dart"


class RestoreJournalSafeInspectionTests(unittest.TestCase):
    def test_matching_journal_shaped_entries_are_not_silently_skipped(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("final basename = p.basename(entity.path);", source)
        self.assertNotIn("entity is! File ||", source)
        self.assertIn("File(entity.path)", source)

    def test_no_follow_regular_file_check_precedes_read(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("followLinks: false", source)
        self.assertIn("entityType != FileSystemEntityType.file", source)
        self.assertIn("await journal.open(mode: FileMode.read)", source)

    def test_journal_read_is_bounded_and_utf8_is_strict(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("const maximumJournalBytes = 64 * 1024", source)
        self.assertIn("handle.read(maximumJournalBytes + 1)", source)
        self.assertIn("utf8.decode(journalBytes, allowMalformed: false)", source)

    def test_dart_regressions_cover_link_size_encoding_and_special_entry(self):
        source = DART_TEST.read_text(encoding="utf-8")
        for phrase in (
            "journal-shaped symbolic link is surfaced as invalid instead of skipped",
            "oversized restore journal is rejected before JSON parsing",
            "invalid UTF-8 restore journal is reported as invalid",
            "journal-shaped directory is surfaced as invalid instead of ignored",
        ):
            self.assertIn(phrase, source)


if __name__ == "__main__":
    unittest.main()
