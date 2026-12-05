from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<SecretKey> _getKey()')
END = SOURCE.index('String _encode(', START)
METHOD = SOURCE[START:END]


class StoredKeySecretKeyBufferCleanupTests(unittest.TestCase):
    def test_decoded_key_is_wrapped_inside_try_finally(self):
        self.assertIn('    try {\n      // SecretKey owns the key material needed by the cryptography operation.', METHOD)
        self.assertIn('      return SecretKey(keyBytes);\n    } finally {', METHOD)

    def test_decoded_working_buffer_is_cleared(self):
        self.assertIn('keyBytes.fillRange(0, keyBytes.length, 0);', METHOD)

    def test_invalid_length_is_cleared_before_throw(self):
        clear = METHOD.index('keyBytes.fillRange(0, keyBytes.length, 0);')
        invalid_throw = METHOD.index("throw StateError('Attachment encryption key is invalid.');")
        self.assertLess(clear, invalid_throw)

    def test_secret_key_creation_precedes_finally_cleanup(self):
        create = METHOD.index('return SecretKey(keyBytes);')
        cleanup = METHOD.rindex('keyBytes.fillRange(0, keyBytes.length, 0);')
        self.assertLess(create, cleanup)


if __name__ == '__main__':
    unittest.main()
