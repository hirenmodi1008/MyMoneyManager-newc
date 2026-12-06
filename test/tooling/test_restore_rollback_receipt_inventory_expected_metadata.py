import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_receipt_inventory.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_receipt_inventory_test.dart"


class RestoreRollbackReceiptInventoryExpectedMetadataTests(unittest.TestCase):
    def test_expected_metadata_is_validated_before_filesystem_traversal(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("if (!_isCanonicalExpectedInventory(expectedSnapshot)) return false;", source)
        self.assertLess(
            source.index("if (!_isCanonicalExpectedInventory(expectedSnapshot)) return false;"),
            source.index("final actual = await build(directory);"),
        )

    def test_expected_inventory_checks_bounds_digest_and_sorted_unique_paths(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("expected.records.length != expected.fileCount", source)
        self.assertIn("summedBytes == expected.totalBytes", source)
        self.assertIn(r"RegExp(r'^[0-9a-f]{64}$')", source)
        self.assertIn("previousPath.compareTo(record.relativePath) >= 0", source)
        self.assertIn("record.length > maximumFileBytes", source)

    def test_behavior_tests_cover_malformed_expected_inventory(self):
        test = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("rejects expected inventory with inconsistent aggregate metadata", test)
        self.assertIn("rejects expected inventory with noncanonical digest", test)
        self.assertIn("rejects expected inventory with duplicate or unsorted paths", test)


if __name__ == "__main__":
    unittest.main()
