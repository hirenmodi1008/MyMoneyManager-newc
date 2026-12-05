from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()


class EncryptedAttachmentSafeWriteTests(unittest.TestCase):
    def test_transaction_identifier_is_a_safe_path_component(self):
        self.assertIn("RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(transactionId)", SOURCE)

    def test_receipt_directories_are_checked_without_following_links(self):
        self.assertIn('Future<void> _ensureRealReceiptDirectory(String path)', SOURCE)
        self.assertIn('FileSystemEntity.type(path, followLinks: false)', SOURCE)
        self.assertIn('_ensureRealReceiptDirectory(transactionRoot)', SOURCE)

    def test_source_read_has_a_hard_limit_and_length_consistency_check(self):
        self.assertIn('maximumPlaintextBytes = 15 * 1024 * 1024', SOURCE)
        self.assertIn('handle.read(maximumPlaintextBytes + 1)', SOURCE)
        self.assertIn('bytes.length != advertisedLength', SOURCE)

    def test_sensitive_buffers_are_cleared(self):
        self.assertIn('plain.fillRange(0, plain.length, 0)', SOURCE)
        self.assertIn('nonce?.fillRange(0, nonce.length, 0)', SOURCE)
        self.assertIn('payload.fillRange(0, payload.length, 0)', SOURCE)

    def test_destination_is_checked_before_creation(self):
        self.assertIn('FileSystemEntity.type(destination.path, followLinks: false)', SOURCE)
        self.assertIn('FileSystemEntityType.notFound', SOURCE)


if __name__ == '__main__':
    unittest.main()
