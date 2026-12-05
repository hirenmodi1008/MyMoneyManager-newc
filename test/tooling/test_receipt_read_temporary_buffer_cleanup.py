from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<Uint8List> read(')
END = SOURCE.index('Future<void> remove(', START)
METHOD = SOURCE[START:END]


class ReceiptReadTemporaryBufferCleanupTests(unittest.TestCase):
    def test_payload_and_crypto_component_copies_are_cleared(self):
        for expression in (
            'payload.fillRange(0, payload.length, 0);',
            'nonce?.fillRange(0, nonce.length, 0);',
            'cipherText?.fillRange(0, cipherText.length, 0);',
            'macBytes?.fillRange(0, macBytes.length, 0);',
        ):
            with self.subTest(expression=expression):
                self.assertIn(expression, METHOD)

    def test_plaintext_is_copied_for_caller_then_cleared(self):
        copy = METHOD.index('return Uint8List.fromList(clear);')
        cleanup = METHOD.index('clear.fillRange(0, clear.length, 0);', copy)
        self.assertLess(copy, cleanup)

    def test_all_temporary_buffers_are_covered_by_finally(self):
        finally_block = METHOD.index('} finally {', METHOD.index('final payload ='))
        for expression in (
            'payload.fillRange(0, payload.length, 0);',
            'nonce?.fillRange(0, nonce.length, 0);',
            'cipherText?.fillRange(0, cipherText.length, 0);',
            'macBytes?.fillRange(0, macBytes.length, 0);',
        ):
            self.assertGreater(METHOD.index(expression), finally_block)

    def test_short_payload_is_rejected_inside_cleanup_scope(self):
        check = METHOD.index('if (payload.length < 28)')
        cleanup = METHOD.index('payload.fillRange(0, payload.length, 0);')
        self.assertLess(check, cleanup)
        self.assertIn('} finally {', METHOD[check:cleanup])


if __name__ == '__main__':
    unittest.main()
