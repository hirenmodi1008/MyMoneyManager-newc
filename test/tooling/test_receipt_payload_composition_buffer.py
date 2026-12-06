from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Uint8List _composeReceiptPayload(')
END = SOURCE.index('Future<void> _ensureRealReceiptDirectory(', START)
HELPER = SOURCE[START:END]
ADD_START = SOURCE.index('Future<void> add({')
ADD_END = SOURCE.index('Future<Uint8List> read(', ADD_START)
ADD = SOURCE[ADD_START:ADD_END]


class ReceiptPayloadCompositionBufferTests(unittest.TestCase):
    def test_payload_is_allocated_to_exact_combined_length(self):
        self.assertIn(
            'Uint8List(nonce.length + cipherText.length + mac.length)', HELPER
        )

    def test_components_are_copied_directly_into_output(self):
        self.assertGreaterEqual(HELPER.count('payload.setRange('), 3)
        self.assertIn('offset += nonce.length;', HELPER)
        self.assertIn('offset += cipherText.length;', HELPER)

    def test_old_growable_spread_copy_is_not_used(self):
        self.assertNotIn('Uint8List.fromList([...nonce', ADD)

    def test_partial_output_is_cleared_when_composition_fails(self):
        catch = HELPER.index('} catch (_) {')
        clear = HELPER.index('payload.fillRange(0, payload.length, 0);', catch)
        rethrow = HELPER.index('rethrow;', clear)
        self.assertLess(catch, clear)
        self.assertLess(clear, rethrow)


if __name__ == '__main__':
    unittest.main()
