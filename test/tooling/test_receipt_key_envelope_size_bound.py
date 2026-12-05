from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()


class ReceiptKeyEnvelopeSizeBoundTests(unittest.TestCase):
    def test_encoded_envelope_has_strict_limit(self):
        self.assertIn('maximumEncodedEnvelopeCharacters = 4096', SOURCE)
        self.assertIn('envelope.isEmpty || envelope.length > maximumEncodedEnvelopeCharacters', SOURCE)

    def test_portable_import_guards_before_decoding(self):
        start = SOURCE.index('Future<void> importPortableKeyEnvelope(')
        guard = SOURCE.index('_requireBoundedReceiptKeyEnvelope(envelope)', start)
        decode = SOURCE.index('base64Url.decode(envelope)', start)
        self.assertLess(guard, decode)

    def test_recovery_import_guards_before_recovery_key_decode(self):
        start = SOURCE.index('Future<void> importRecoveryKeyProtectedEnvelope(')
        guard = SOURCE.index('_requireBoundedReceiptKeyEnvelope(envelope)', start)
        decode = SOURCE.index('_decodeRecoveryKey(recoveryKey)', start)
        self.assertLess(guard, decode)

    def test_portable_decrypt_guards_before_decoding(self):
        start = SOURCE.index('Future<List<int>> decryptPortableReceiptKeyEnvelope(')
        guard = SOURCE.index('_requireBoundedReceiptKeyEnvelope(envelope)', start)
        decode = SOURCE.index('base64Url.decode(envelope)', start)
        self.assertLess(guard, decode)


if __name__ == '__main__':
    unittest.main()
