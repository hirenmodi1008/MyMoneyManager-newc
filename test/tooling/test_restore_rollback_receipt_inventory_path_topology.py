import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_receipt_inventory.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_receipt_inventory_test.dart"


class RestoreRollbackReceiptInventoryPathTopologyTests(unittest.TestCase):
    def test_expected_inventory_rejects_file_as_ancestor_of_another_file(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("final seenFilePaths = <String>{};", source)
        self.assertIn("final parentFilePath = pathParts.take(depth).join(p.separator);", source)
        self.assertIn("if (seenFilePaths.contains(parentFilePath))", source)
        self.assertIn("seenFilePaths.add(record.relativePath);", source)

    def test_behavior_test_covers_impossible_file_directory_topology(self):
        test = DART_TEST.read_text(encoding="utf-8")
        self.assertIn(
            "rejects expected file path that is parent of another file path",
            test,
        )
        self.assertIn("relativePath: 'folder/receipt'", test)


if __name__ == "__main__":
    unittest.main()
