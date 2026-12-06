from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<Uint8List> _readBoundedReceiptPayload(')
END = SOURCE.index('List<int> _randomBytes(', START)
METHOD = SOURCE[START:END]


class BoundedReceiptPayloadBufferCleanupTests(unittest.TestCase):
    def test_encrypted_payload_is_copied_for_caller(self):
        self.assertIn('return Uint8List.fromList(payload);', METHOD)

    def test_temporary_payload_buffer_is_cleared(self):
        self.assertIn('payload.fillRange(0, payload.length, 0);', METHOD)

    def test_payload_copy_precedes_cleanup_inside_finally(self):
        copy = METHOD.index('return Uint8List.fromList(payload);')
        finally_block = METHOD.index('finally {', copy)
        cleanup = METHOD.index('payload.fillRange(0, payload.length, 0);', finally_block)
        self.assertLess(copy, finally_block)
        self.assertLess(finally_block, cleanup)

    def test_cleanup_runs_for_invalid_payload_and_copy_failure(self):
        self.assertIn('try {\n        if (payload.length != advertisedLength ||', METHOD)
        self.assertIn('} finally {\n        // The returned copy belongs to the caller; clear this temporary read buffer.', METHOD)

    def test_file_handle_still_closes_after_buffer_cleanup(self):
        cleanup = METHOD.index('payload.fillRange(0, payload.length, 0);')
        close = METHOD.index('await handle.close();')
        self.assertLess(cleanup, close)
        self.assertIn('} finally {\n      await handle.close();\n    }', METHOD)


if __name__ == '__main__':
    unittest.main()
