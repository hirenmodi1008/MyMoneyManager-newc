from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()


def method_between(start_marker: str, end_marker: str) -> str:
    start = SOURCE.index(start_marker)
    end = SOURCE.index(end_marker, start)
    return SOURCE[start:end]


class ReceiptAddReadAadBufferCleanupTests(unittest.TestCase):
    def test_add_assigns_aad_to_owned_buffer(self):
        method = method_between('Future<void> add(', 'Future<Uint8List> read(')
        self.assertIn('List<int>? aad;', method)
        self.assertIn("aad = utf8Bytes('${profileId.value}|$transactionId');", method)
        self.assertIn('aad: aad,', method)

    def test_add_clears_aad_in_finally(self):
        method = method_between('Future<void> add(', 'Future<Uint8List> read(')
        self.assertIn('} finally {', method)
        self.assertIn('aad?.fillRange(0, aad.length, 0);', method)

    def test_read_assigns_aad_to_owned_buffer(self):
        method = method_between('Future<Uint8List> read(', 'Future<void> remove(')
        self.assertIn('List<int>? aad;', method)
        self.assertIn("aad = utf8Bytes('${profileId.value}|$transactionId');", method)
        self.assertIn('aad: aad,', method)

    def test_read_clears_aad_in_finally(self):
        method = method_between('Future<Uint8List> read(', 'Future<void> remove(')
        self.assertIn('} finally {', method)
        self.assertIn('aad?.fillRange(0, aad.length, 0);', method)


if __name__ == '__main__':
    unittest.main()
