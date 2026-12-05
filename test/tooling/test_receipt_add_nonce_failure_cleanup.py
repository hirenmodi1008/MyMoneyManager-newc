from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<void> add({')
END = SOURCE.index('Future<Uint8List> read(', START)
METHOD = SOURCE[START:END]


class ReceiptAddNonceFailureCleanupTests(unittest.TestCase):
    def test_nonce_generation_is_inside_plaintext_cleanup_try(self):
        plain = METHOD.index('final plain = await _readBoundedSourceFile(source);')
        try_start = METHOD.index('    try {', plain)
        nonce = METHOD.index('nonce = _randomBytes(12);', try_start)
        cleanup = METHOD.index('plain.fillRange(0, plain.length, 0);', try_start)
        self.assertLess(plain, try_start)
        self.assertLess(try_start, nonce)
        self.assertLess(nonce, cleanup)

    def test_nonce_is_nullable_and_cleanup_is_safe_before_allocation(self):
        self.assertIn('List<int>? nonce;', METHOD)
        self.assertIn('nonce?.fillRange(0, nonce.length, 0);', METHOD)

    def test_encryption_and_payload_encoding_still_use_nonce(self):
        self.assertIn('nonce: nonce,', METHOD)
        self.assertIn('payload = _composeReceiptPayload(', METHOD)
        helper_start = SOURCE.index('Uint8List _composeReceiptPayload(')
        helper_end = SOURCE.index('Future<void> _ensureRealReceiptDirectory(', helper_start)
        helper = SOURCE[helper_start:helper_end]
        self.assertIn('payload.setRange(offset, offset + nonce.length, nonce);', helper)


if __name__ == '__main__':
    unittest.main()
