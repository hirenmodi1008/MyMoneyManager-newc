from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
IMPORT_START = SOURCE.index('Future<void> importPortableKeyEnvelope(')
IMPORT_END = SOURCE.index("/// Wraps this profile's receipt key directly", IMPORT_START)
IMPORT = SOURCE[IMPORT_START:IMPORT_END]
DECRYPT_START = SOURCE.index('Future<List<int>> decryptPortableKeyEnvelope(')
DECRYPT_END = SOURCE.index('/// Restores a receipt key only when no key exists', DECRYPT_START)
DECRYPT = SOURCE[DECRYPT_START:DECRYPT_END]


class PortableEnvelopeImportBufferCleanupTests(unittest.TestCase):
    def test_import_delegates_to_read_only_decrypt_and_clears_returned_key(self):
        self.assertIn('decryptPortableKeyEnvelope(', IMPORT)
        self.assertIn('await _storage.write(key: _keyName, value: _encode(clear));', IMPORT)
        self.assertIn('clear.fillRange(0, clear.length, 0);', IMPORT)
        self.assertIn('} finally {', IMPORT)

    def test_decrypt_owns_and_clears_decoded_crypto_buffers(self):
        for name in ('salt', 'nonce', 'cipherText', 'mac'):
            with self.subTest(name=name):
                self.assertIn(f'{name} = base64Url.decode(', DECRYPT)
                self.assertIn(f'{name}?.fillRange(0, {name}.length, 0);', DECRYPT)
        self.assertIn('passwordBytes.fillRange(0, passwordBytes.length, 0);', DECRYPT)
        self.assertIn('clear?.fillRange(0, clear.length, 0);', DECRYPT)

    def test_read_only_decrypt_returns_independent_mutable_key_copy(self):
        self.assertIn('return List<int>.from(clear);', DECRYPT)

    def test_validation_and_crypto_contract_are_preserved(self):
        self.assertIn("decoded['profile'] != profileId.value", DECRYPT)
        self.assertIn("decoded['iterations'] != 310000", DECRYPT)
        self.assertIn('salt.length != 32 || nonce.length != 12', DECRYPT)
        self.assertIn('cipherText.length != 32 || mac.length != 16', DECRYPT)
        self.assertIn('on SecretBoxAuthenticationError', DECRYPT)


if __name__ == '__main__':
    unittest.main()
