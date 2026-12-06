from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<String> exportPortableKeyEnvelope(')
END = SOURCE.index('/// Restores a receipt key only when no key exists for this profile.', START)
METHOD = SOURCE[START:END]


class PortableExportEnvelopeOutputBufferCleanupTests(unittest.TestCase):
    def test_key_acquisition_is_inside_cleanup_scope(self):
        try_block = METHOD.index('    try {')
        acquisition = METHOD.index('keyBytes = await (await _getKey()).extractBytes();')
        self.assertLess(try_block, acquisition)

    def test_key_and_password_buffers_are_cleared(self):
        cleanup = METHOD[METHOD.index('    } finally {'):]
        self.assertIn('keyBytes?.fillRange(0, keyBytes.length, 0);', cleanup)
        self.assertIn('passwordBytes?.fillRange(0, passwordBytes.length, 0);', cleanup)

    def test_random_and_associated_data_buffers_are_cleared(self):
        cleanup = METHOD[METHOD.index('    } finally {'):]
        for name in ('salt', 'nonce', 'aad'):
            self.assertIn(f'{name}?.fillRange(0, {name}.length, 0);', cleanup)

    def test_ciphertext_buffer_is_declared_and_used_consistently(self):
        self.assertIn('    List<int>? cipherText;\n', METHOD)
        self.assertIn('cipherText = box.cipherText;', METHOD)
        self.assertNotIn('encryptedBytes', METHOD)

    def test_ciphertext_and_tag_buffers_are_cleared(self):
        cleanup = METHOD[METHOD.index('    } finally {'):]
        self.assertIn('cipherText?.fillRange(0, cipherText.length, 0);', cleanup)
        self.assertIn('macBytes?.fillRange(0, macBytes.length, 0);', cleanup)

    def test_json_serialization_buffer_is_cleared_after_encoding(self):
        self.assertIn('return base64Url.encode(envelopeJsonBytes);', METHOD)
        cleanup = METHOD[METHOD.index('    } finally {'):]
        self.assertIn('envelopeJsonBytes?.fillRange(0, envelopeJsonBytes.length, 0);', cleanup)


if __name__ == '__main__':
    unittest.main()
