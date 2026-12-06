from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<void> add({')
END = SOURCE.index('Future<Uint8List> read(', START)
METHOD = SOURCE[START:END]


class ReceiptAddEncryptionOutputBufferCleanupTests(unittest.TestCase):
    def test_encryption_outputs_are_named_for_cleanup(self):
        self.assertIn('List<int>? aad;', METHOD)
        self.assertIn('List<int>? encryptedBytes;', METHOD)
        self.assertIn('List<int>? macBytes;', METHOD)
        self.assertIn('encryptedBytes = box.cipherText;', METHOD)
        self.assertIn('macBytes = box.mac.bytes;', METHOD)

    def test_payload_is_copied_into_owned_buffer(self):
        self.assertIn('payload = _composeReceiptPayload(', METHOD)
        helper_start = SOURCE.index('Uint8List _composeReceiptPayload(')
        helper_end = SOURCE.index('Future<void> _ensureRealReceiptDirectory(', helper_start)
        self.assertIn('payload.setRange(', SOURCE[helper_start:helper_end])

    def test_all_encryption_temporaries_are_cleared(self):
        cleanup = METHOD[METHOD.index('    } finally {'):METHOD.index('    try {', METHOD.index('    } finally {'))]
        for statement in (
            'plain.fillRange(0, plain.length, 0);',
            'nonce?.fillRange(0, nonce.length, 0);',
            'aad?.fillRange(0, aad.length, 0);',
            'encryptedBytes?.fillRange(0, encryptedBytes.length, 0);',
            'macBytes?.fillRange(0, macBytes.length, 0);',
        ):
            self.assertIn(statement, cleanup)

    def test_storage_payload_still_has_finally_cleanup(self):
        self.assertIn('payload.fillRange(0, payload.length, 0);', METHOD)


if __name__ == '__main__':
    unittest.main()
