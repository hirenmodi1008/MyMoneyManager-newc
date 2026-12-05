from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<Uint8List> read(')
END = SOURCE.index('Future<void> remove(', START)
METHOD = SOURCE[START:END]


class DecryptedReceiptBufferCleanupTests(unittest.TestCase):
    def test_decrypted_bytes_are_copied_for_caller(self):
        self.assertIn('return Uint8List.fromList(clear);', METHOD)

    def test_original_plaintext_buffer_is_cleared(self):
        self.assertIn('clear.fillRange(0, clear.length, 0);', METHOD)

    def test_plaintext_cleanup_is_in_finally_after_copy(self):
        copy = METHOD.index('return Uint8List.fromList(clear);')
        finally_block = METHOD.index('finally {', copy)
        cleanup = METHOD.index('clear.fillRange(0, clear.length, 0);', finally_block)
        self.assertLess(copy, finally_block)
        self.assertLess(finally_block, cleanup)

    def test_existing_return_type_and_decrypt_flow_remain(self):
        self.assertIn('Future<Uint8List> read(', METHOD)
        self.assertIn('await _cipher.decrypt(', METHOD)


if __name__ == '__main__':
    unittest.main()
