from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<String> exportRecoveryKeyProtectedEnvelope(')
END = SOURCE.index('/// Imports a recovery-key-protected receipt key', START)
METHOD = SOURCE[START:END]


class RecoveryExportKeyAcquisitionCleanupTests(unittest.TestCase):
    def test_receipt_key_extraction_occurs_inside_cleanup_scope(self):
        try_block = METHOD.index('    try {')
        extraction = METHOD.index('receiptBytes = await (await _getKey()).extractBytes();')
        self.assertLess(try_block, extraction)

    def test_recovery_key_is_always_cleared(self):
        finally_block = METHOD.index('    } finally {')
        cleanup = METHOD.index('recoveryBytes.fillRange(0, recoveryBytes.length, 0);')
        self.assertLess(finally_block, cleanup)

    def test_receipt_key_buffer_is_conditionally_cleared(self):
        self.assertIn(
            'receiptBytes?.fillRange(0, receiptBytes.length, 0);', METHOD
        )

    def test_encrypt_uses_acquired_receipt_key(self):
        self.assertIn('        receiptBytes,\n        secretKey: SecretKey(recoveryBytes),', METHOD)


if __name__ == '__main__':
    unittest.main()
