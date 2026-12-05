import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/backup_restore_crash_recovery.dart"
DART_TEST = ROOT / "test/core/backup/backup_restore_commit_journal_discovery_test.dart"


class RestoreJournalProfileIdValidationTests(unittest.TestCase):
    def test_embedded_profile_id_is_constrained_before_path_construction(self):
        source = SOURCE.read_text(encoding="utf-8")
        validation = "RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(embeddedProfileId)"
        self.assertIn(validation, source)
        self.assertLess(source.index(validation), source.index("final expectedName ="))

    def test_dart_tests_cover_punctuation_empty_and_overlong_ids(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("journal rejects profile ID containing path punctuation", source)
        self.assertIn("journal rejects empty or overlong profile identifiers", source)
        self.assertIn("List<String>.filled(129, 'a').join()", source)


if __name__ == "__main__":
    unittest.main()
