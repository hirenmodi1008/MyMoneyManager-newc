from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<List<int>> decryptPortableReceiptKeyEnvelope(')
METHOD = SOURCE[START:]


class PortableDecryptTemporaryBufferCleanupTests(unittest.TestCase):
    def test_decoded_envelope_and_components_are_retained_for_cleanup(self):
        for declaration in (
            'Uint8List? envelopeBytes;',
            'Uint8List? salt;',
            'Uint8List? nonce;',
            'Uint8List? cipherText;',
            'Uint8List? mac;',
        ):
            with self.subTest(declaration=declaration):
                self.assertIn(declaration, METHOD)

    def test_every_temporary_envelope_buffer_is_cleared(self):
        for cleanup in (
            'envelopeBytes?.fillRange(0, envelopeBytes.length, 0);',
            'salt?.fillRange(0, salt.length, 0);',
            'nonce?.fillRange(0, nonce.length, 0);',
            'cipherText?.fillRange(0, cipherText.length, 0);',
            'mac?.fillRange(0, mac.length, 0);',
        ):
            with self.subTest(cleanup=cleanup):
                self.assertIn(cleanup, METHOD)

    def test_password_buffer_is_cleared_in_finally(self):
        self.assertIn('passwordBytes.fillRange(0, passwordBytes.length, 0);', METHOD)
        self.assertIn('  } finally {\n    passwordBytes.fillRange', METHOD)

    def test_failed_decryption_clears_plaintext_but_success_transfers_ownership(self):
        self.assertIn('var clearOwnershipTransferred = false;', METHOD)
        self.assertIn('clearOwnershipTransferred = true;\n    return clear;', METHOD)
        self.assertIn('if (!clearOwnershipTransferred) {\n      clear?.fillRange(0, clear.length, 0);', METHOD)

    def test_returned_key_cleanup_responsibility_is_documented(self):
        self.assertIn('MUST clear it after its verification operation completes.', METHOD)


if __name__ == '__main__':
    unittest.main()
