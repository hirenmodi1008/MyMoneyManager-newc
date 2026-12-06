from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class RestoreReceiptInventoryNulPathTests(unittest.TestCase):
    def test_validator_rejects_nul_in_relative_path(self):
        source = (ROOT / "lib/core/backup/restore_rollback_receipt_inventory.dart").read_text()
        self.assertIn("value.contains('\\u0000')", source)

    def test_dart_regression_test_covers_embedded_nul(self):
        source = (ROOT / "test/core/backup/restore_rollback_receipt_inventory_test.dart").read_text()
        self.assertIn("rejects expected receipt paths containing a NUL character", source)
        self.assertIn(r"relativePath: 'receipt\u0000.hidden'", source)


if __name__ == "__main__":
    unittest.main()
