import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_executor.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_executor_safety_source_test.dart"


class RestoreRollbackPostInstallTableCountVerificationTests(unittest.TestCase):
    def test_post_restore_table_counts_match_authenticated_previous_generation(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("_sameTableCounts(", source)
        self.assertIn("postRestore.tableCounts", source)
        self.assertIn("authenticatedRollback.tableCounts", source)
        self.assertIn("if (actual.length != expected.length) return false;", source)
        self.assertIn("if (actual[entry.key] != entry.value) return false;", source)

    def test_dart_source_contract_test_covers_table_count_comparison(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("post-rollback verification compares every authenticated table count", source)


if __name__ == "__main__":
    unittest.main()
