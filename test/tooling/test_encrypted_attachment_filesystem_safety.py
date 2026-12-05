from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
class EncryptedAttachmentFilesystemSafetyTests(unittest.TestCase):
    def test_profile_and_transaction_scoped_path(self):
        self.assertIn("parts[0] != 'private_receipts'", SOURCE)
        self.assertIn('parts[1] != profileId.value', SOURCE)
        self.assertIn('parts[2] != transactionId', SOURCE)
        self.assertIn('p.normalize(relativePath) != relativePath', SOURCE)
    def test_no_follow_parent_checks(self):
        self.assertIn('FileSystemEntity.type(root.path, followLinks: false)', SOURCE)
        self.assertIn('FileSystemEntity.type(current, followLinks: false)', SOURCE)
    def test_regular_file_leaf_required_for_read(self):
        self.assertIn('requireLeaf: true', SOURCE)
        self.assertIn('leafType != FileSystemEntityType.file', SOURCE)
    def test_payload_read_bounded(self):
        self.assertIn('15 * 1024 * 1024 + 28', SOURCE)
        self.assertIn('handle.read(maximumPayloadBytes + 1)', SOURCE)
        self.assertIn('payload.length != advertisedLength', SOURCE)
    def test_remove_validates_before_database_delete(self):
        start = SOURCE.index('Future<void> remove(')
        resolve = SOURCE.index('_resolveReceiptFile(', start)
        delete = SOURCE.index("txn.delete(\n        'transaction_attachments'", start)
        self.assertLess(resolve, delete)
if __name__ == '__main__': unittest.main()
