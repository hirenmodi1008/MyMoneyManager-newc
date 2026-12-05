import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_crypto_authenticator.dart"


class RestoreRollbackCryptoAuthenticatorResourceBoundsTests(unittest.TestCase):
    def test_attachment_count_is_bounded_before_rows_are_loaded(self):
        source = SOURCE.read_text(encoding="utf-8")
        count_guard = source.index("countedAttachmentRows > maximumAttachmentCount")
        row_query = source.index("final attachments = await db.query(")
        self.assertLess(count_guard, row_query)
        self.assertIn("maximumAttachmentCount = 10000", source)
        self.assertIn("attachment-count safety limit", source)

    def test_non_positive_resource_limits_are_rejected(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("maximumAttachmentCount < 1", source)
        self.assertIn("maximumTotalEncryptedReceiptBytes < 28", source)
        self.assertIn("Rollback receipt resource limits are invalid", source)

    def test_total_encrypted_receipt_bytes_are_bounded(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("maximumTotalEncryptedReceiptBytes = 2 * 1024 * 1024 * 1024", source)
        self.assertIn("totalEncryptedReceiptBytes += advertisedLength", source)
        self.assertIn("totalEncryptedReceiptBytes > maximumTotalEncryptedReceiptBytes", source)
        self.assertIn("total encrypted-size safety limit", source)

    def test_per_receipt_size_and_bounded_read_remain_enforced(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("15 * 1024 * 1024 + 28", source)
        self.assertIn("handle.read(maximumEncryptedReceiptBytes + 1)", source)


if __name__ == "__main__":
    unittest.main()
