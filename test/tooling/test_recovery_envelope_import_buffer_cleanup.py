from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<void> importRecoveryKeyProtectedEnvelope(')
END = SOURCE.index('List<int> _decodeRecoveryKey', START)
METHOD = SOURCE[START:END]


class RecoveryEnvelopeImportBufferCleanupTests(unittest.TestCase):
    def test_encoded_envelope_is_decoded_into_owned_buffer(self):
        self.assertIn('envelopeBytes = base64Url.decode(envelope);', METHOD)
        self.assertIn('utf8.decode(envelopeBytes)', METHOD)

    def test_crypto_component_buffers_are_owned_and_cleared(self):
        for name in ('nonce', 'cipherText', 'mac'):
            with self.subTest(name=name):
                self.assertIn(f'{name} = base64Url.decode(', METHOD)
                self.assertIn(f'{name}?.fillRange(0, {name}.length, 0);', METHOD)

    def test_sensitive_key_material_still_cleared(self):
        self.assertIn('recoveryBytes.fillRange(0, recoveryBytes.length, 0);', METHOD)
        self.assertIn('clear?.fillRange(0, clear.length, 0);', METHOD)

    def test_all_new_temporary_buffers_are_cleared_in_finally(self):
        finally_start = METHOD.index('} finally {')
        for expression in (
            'envelopeBytes?.fillRange(0, envelopeBytes.length, 0);',
            'nonce?.fillRange(0, nonce.length, 0);',
            'cipherText?.fillRange(0, cipherText.length, 0);',
            'mac?.fillRange(0, mac.length, 0);',
        ):
            with self.subTest(expression=expression):
                self.assertGreater(METHOD.index(expression), finally_start)

    def test_existing_envelope_validation_and_authentication_remain(self):
        self.assertIn("decoded['profile'] != profileId.value", METHOD)
        self.assertIn('nonce.length != 12 || cipherText.length != 32 || mac.length != 16', METHOD)
        self.assertIn('on SecretBoxAuthenticationError', METHOD)


if __name__ == '__main__':
    unittest.main()
