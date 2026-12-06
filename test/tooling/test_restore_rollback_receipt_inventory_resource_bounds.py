import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_receipt_inventory.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_receipt_inventory_test.dart"


class RestoreRollbackReceiptInventoryResourceBoundsTests(unittest.TestCase):
    def test_default_file_and_aggregate_limits_are_present(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("maximumFileCount = 10000", source)
        self.assertIn("maximumFileBytes = 15 * 1024 * 1024 + 28", source)
        self.assertIn("maximumTotalBytes = 2 * 1024 * 1024 * 1024", source)

    def test_streaming_hash_replaces_unbounded_read_as_bytes(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("final sink = _sha256.newHashSink()", source)
        self.assertIn("handle.read(remaining >= 64 * 1024", source)
        self.assertNotIn("readAsBytes()", source)

    def test_file_count_and_total_bytes_are_checked_before_reading(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("files.length >= maximumFileCount", source)
        self.assertIn("advertisedLength > maximumTotalBytes - totalBytes", source)
        self.assertIn("advertisedLength > maximumFileBytes", source)

    def test_file_growth_and_shrinkage_are_rejected(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("actualLength > advertisedLength", source)
        self.assertIn("actualLength != advertisedLength", source)

    def test_dart_behavior_tests_cover_limits_and_inventory_determinism(self):
        test = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("hashes receipts and produces a stable sorted inventory", test)
        self.assertIn("rejects file count beyond configured limit", test)
        self.assertIn("rejects aggregate size beyond configured limit", test)
        self.assertIn("rejects per-file size beyond configured limit", test)
        self.assertIn("rejects invalid resource limits", test)


if __name__ == "__main__":
    unittest.main()
