from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<Uint8List> _readBoundedSourceFile(')
END = SOURCE.index('Future<File> _resolveReceiptFile(', START)
METHOD = SOURCE[START:END]


class BoundedSourceFileBufferCleanupTests(unittest.TestCase):
    def test_plaintext_is_copied_for_caller(self):
        self.assertIn('return Uint8List.fromList(bytes);', METHOD)

    def test_temporary_source_buffer_is_cleared(self):
        self.assertIn('bytes.fillRange(0, bytes.length, 0);', METHOD)

    def test_cleanup_runs_in_finally_after_copy(self):
        copy = METHOD.index('return Uint8List.fromList(bytes);')
        cleanup_finally = METHOD.index('} finally {', copy)
        cleanup = METHOD.index('bytes.fillRange(0, bytes.length, 0);', cleanup_finally)
        self.assertLess(copy, cleanup_finally)
        self.assertLess(cleanup_finally, cleanup)

    def test_file_handle_closes_in_outer_finally(self):
        self.assertIn('await handle.close();', METHOD)
        self.assertIn('} finally {\n      await handle.close();\n    }', METHOD)


if __name__ == '__main__':
    unittest.main()
