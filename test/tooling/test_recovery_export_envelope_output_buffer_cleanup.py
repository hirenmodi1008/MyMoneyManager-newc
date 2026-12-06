from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<String> exportRecoveryKeyProtectedEnvelope(')
END = SOURCE.index('/// Imports a recovery-key-protected receipt key', START)
METHOD = SOURCE[START:END]


class RecoveryExportEnvelopeOutputBufferCleanupTests(unittest.TestCase):
    def test_nonce_buffer_is_cleared_in_finally(self):
        finally_block = METHOD.index('    } finally {')
        cleanup = METHOD[finally_block:]
        self.assertIn('nonce?.fillRange(0, nonce.length, 0);', cleanup)

    def test_ciphertext_buffer_is_cleared_in_finally(self):
        finally_block = METHOD.index('    } finally {')
        cleanup = METHOD[finally_block:]
        self.assertIn('cipherText?.fillRange(0, cipherText.length, 0);', cleanup)

    def test_authentication_tag_buffer_is_cleared_in_finally(self):
        finally_block = METHOD.index('    } finally {')
        cleanup = METHOD[finally_block:]
        self.assertIn('macBytes?.fillRange(0, macBytes.length, 0);', cleanup)

    def test_encoded_envelope_uses_buffers_before_cleanup(self):
        self.assertIn("'ciphertext': base64Url.encode(cipherText),", METHOD)
        self.assertIn("'mac': base64Url.encode(macBytes),", METHOD)


if __name__ == '__main__':
    unittest.main()
