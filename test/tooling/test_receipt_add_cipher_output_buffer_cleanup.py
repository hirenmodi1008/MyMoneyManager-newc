from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()
START = SOURCE.index("Future<void> add({")
END = SOURCE.index("Future<Uint8List> read(", START)
METHOD = SOURCE[START:END]


class ReceiptAddCipherOutputBufferCleanupTests(unittest.TestCase):
    def test_ciphertext_and_mac_are_captured_as_temporary_buffers(self):
        self.assertIn("encryptedBytes = box.cipherText;", METHOD)
        self.assertIn("macBytes = box.mac.bytes;", METHOD)

    def test_payload_is_copied_before_intermediate_buffers_are_cleared(self):
        copy = METHOD.index("payload = _composeReceiptPayload(")
        cleanup = METHOD.index("encryptedBytes?.fillRange(0, encryptedBytes.length, 0);")
        self.assertLess(copy, cleanup)
        helper_start = SOURCE.index("Uint8List _composeReceiptPayload(")
        helper_end = SOURCE.index("Future<void> _ensureRealReceiptDirectory(", helper_start)
        helper = SOURCE[helper_start:helper_end]
        self.assertIn("payload.setRange(", helper)

    def test_ciphertext_and_mac_cleanup_are_in_encryption_finally(self):
        encrypt = METHOD.index("final box = await _cipher.encrypt(")
        finally_block = METHOD.index("    } finally {", encrypt)
        clear_cipher = METHOD.index("encryptedBytes?.fillRange(0, encryptedBytes.length, 0);", finally_block)
        clear_mac = METHOD.index("macBytes?.fillRange(0, macBytes.length, 0);", finally_block)
        self.assertGreater(finally_block, encrypt)
        self.assertGreater(clear_cipher, finally_block)
        self.assertGreater(clear_mac, clear_cipher)

    def test_plaintext_and_nonce_cleanup_remain_in_same_scope(self):
        finally_block = METHOD.index("    } finally {")
        cleanup = METHOD[finally_block:]
        self.assertIn("plain.fillRange(0, plain.length, 0);", cleanup)
        self.assertIn("nonce?.fillRange(0, nonce.length, 0);", cleanup)


if __name__ == "__main__":
    unittest.main()
