from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<String> exportRecoveryKeyProtectedEnvelope(')
END = SOURCE.index('/// Imports a recovery-key-protected receipt key', START)
METHOD = SOURCE[START:END]


class RecoveryExportEnvelopeSerializationBufferCleanupTests(unittest.TestCase):
    def test_associated_data_is_owned_by_cleanup_scope(self):
        self.assertIn('List<int>? aad;', METHOD)
        self.assertIn("aad = utf8.encode('MMM|receipt-recovery|v1|${profileId.value}');", METHOD)
        cleanup = METHOD[METHOD.index('    } finally {'):]
        self.assertIn('aad?.fillRange(0, aad.length, 0);', cleanup)

    def test_json_utf8_buffer_is_captured_before_encoding(self):
        self.assertIn('envelopeJsonBytes = utf8.encode(jsonEncode({', METHOD)
        self.assertIn('return base64Url.encode(envelopeJsonBytes);', METHOD)

    def test_json_utf8_buffer_is_cleared_in_finally(self):
        cleanup = METHOD[METHOD.index('    } finally {'):]
        self.assertIn('envelopeJsonBytes?.fillRange(0, envelopeJsonBytes.length, 0);', cleanup)

    def test_recovery_and_receipt_key_buffers_remain_cleared(self):
        cleanup = METHOD[METHOD.index('    } finally {'):]
        self.assertIn('receiptBytes?.fillRange(0, receiptBytes.length, 0);', cleanup)
        self.assertIn('recoveryBytes.fillRange(0, recoveryBytes.length, 0);', cleanup)


if __name__ == '__main__':
    unittest.main()
