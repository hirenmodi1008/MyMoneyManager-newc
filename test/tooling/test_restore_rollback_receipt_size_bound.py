import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_crypto_authenticator.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_crypto_authenticator_filesystem_safety_source_test.dart"


class RestoreRollbackReceiptSizeBoundTests(unittest.TestCase):
    def test_receipt_size_is_validated_and_read_is_bounded(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("maximumEncryptedReceiptBytes = 15 * 1024 * 1024 + 28", source)
        self.assertIn("advertisedLength > maximumEncryptedReceiptBytes", source)
        self.assertIn("handle.read(maximumEncryptedReceiptBytes + 1)", source)
        self.assertIn("payload.length != advertisedLength", source)

    def test_dart_source_contract_test_covers_bounded_read(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("receipt authentication bounds the file read to the supported size", source)


if __name__ == "__main__":
    unittest.main()
