from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()
START = SOURCE.index("Future<SecretKey> _getKey()")
END = SOURCE.index("String _encode(", START)
METHOD = SOURCE[START:END]


class AttachmentKeyGenerationCleanupTests(unittest.TestCase):
    def test_generated_key_bytes_are_cleared_in_finally(self):
        self.assertIn('final generatedBytes = List<int>.generate(32', METHOD)
        self.assertIn('generatedBytes.fillRange(0, generatedBytes.length, 0)', METHOD)
        self.assertGreater(METHOD.index('finally'), METHOD.index('_storage.write'))

    def test_invalid_decoded_key_is_cleared_before_error(self):
        check = METHOD.index('if (keyBytes.length != 32)')
        clear = METHOD.index('keyBytes.fillRange(0, keyBytes.length, 0)', check)
        error = METHOD.index("throw StateError('Attachment encryption key is invalid.')", check)
        self.assertLess(clear, error)

    def test_stored_key_is_reread_after_generation(self):
        self.assertIn('encoded = await _storage.read(key: _keyName)', METHOD)


if __name__ == '__main__':
    unittest.main()
