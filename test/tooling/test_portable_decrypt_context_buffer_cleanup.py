from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<List<int>> decryptPortableReceiptKeyEnvelope({')
METHOD = SOURCE[START:]


class PortableDecryptContextBufferCleanupTests(unittest.TestCase):
    def test_hkdf_info_buffer_is_explicitly_allocated_and_used(self):
        self.assertIn('List<int>? hkdfInfo;', METHOD)
        self.assertIn(
            "hkdfInfo = utf8.encode('MyMoneyManager/receipt-key-wrap/v1');",
            METHOD,
        )
        self.assertIn('info: hkdfInfo,', METHOD)

    def test_aad_buffer_is_explicitly_allocated_and_used(self):
        self.assertIn('List<int>? aad;', METHOD)
        self.assertIn(
            "aad = utf8.encode('MMM|receipt-key|v1|${profileId.value}');",
            METHOD,
        )
        self.assertIn('aad: aad,', METHOD)

    def test_context_buffers_are_cleared_in_finally(self):
        cleanup = METHOD[ METHOD.index('  } finally {'): ]
        self.assertIn('hkdfInfo?.fillRange(0, hkdfInfo.length, 0);', cleanup)
        self.assertIn('aad?.fillRange(0, aad.length, 0);', cleanup)

    def test_returned_key_ownership_transfer_remains_intact(self):
        self.assertIn('clearOwnershipTransferred = true;', METHOD)
        self.assertIn('if (!clearOwnershipTransferred)', METHOD)
        self.assertIn('return clear;', METHOD)


if __name__ == '__main__':
    unittest.main()
