import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_receipt_inventory.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_receipt_inventory_test.dart"


class RestoreRollbackReceiptInventoryDirectoryBoundsTests(unittest.TestCase):
    def test_directory_count_is_bounded(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("maximumDirectoryCount = 10000", source)
        self.assertIn("directoryCount > maximumDirectoryCount", source)
        self.assertIn("directory-count safety limit", source)

    def test_relative_path_depth_is_bounded_for_files_and_directories(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("maximumPathDepth = 32", source)
        self.assertIn("relativeDirectory.split(p.separator).length > maximumPathDepth", source)
        self.assertIn("relative.split(p.separator).length > maximumPathDepth", source)

    def test_dart_tests_cover_directory_and_depth_limits(self):
        test = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("rejects directory count beyond configured limit", test)
        self.assertIn("rejects excessive nested directory depth", test)
        self.assertIn("maximumDirectoryCount: -1", test)
        self.assertIn("maximumPathDepth: 0", test)


if __name__ == "__main__":
    unittest.main()
