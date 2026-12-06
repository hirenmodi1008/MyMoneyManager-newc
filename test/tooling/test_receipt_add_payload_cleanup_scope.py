from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
START = SOURCE.index('Future<void> add({')
END = SOURCE.index('Future<Uint8List> read(', START)
METHOD = SOURCE[START:END]


class ReceiptAddPayloadCleanupScopeTests(unittest.TestCase):
    def test_payload_cleanup_scope_starts_before_documents_directory_lookup(self):
        payload = METHOD.index('payload = _composeReceiptPayload(')
        cleanup_try = METHOD.index('    try {', payload)
        documents = METHOD.index('getApplicationDocumentsDirectory()', cleanup_try)
        cleanup = METHOD.index('payload.fillRange(0, payload.length, 0);', cleanup_try)
        self.assertLess(payload, cleanup_try)
        self.assertLess(cleanup_try, documents)
        self.assertLess(documents, cleanup)

    def test_directory_and_destination_failures_are_inside_cleanup_scope(self):
        cleanup_try = METHOD.index('    try {', METHOD.index('payload = _composeReceiptPayload('))
        cleanup_finally = METHOD.index('    } finally {', cleanup_try)
        for operation in (
            'FileSystemEntity.type(root.path, followLinks: false)',
            '_ensureRealReceiptDirectory(receiptRoot)',
            '_ensureRealReceiptDirectory(profileRoot)',
            '_ensureRealReceiptDirectory(transactionRoot)',
            'destination.writeAsBytes(payload, flush: true)',
        ):
            self.assertGreater(METHOD.index(operation), cleanup_try)
            self.assertLess(METHOD.index(operation), cleanup_finally)

    def test_payload_has_single_outer_cleanup_point(self):
        self.assertEqual(METHOD.count('payload.fillRange(0, payload.length, 0);'), 1)
        self.assertIn("    } finally {\n      // Keep the encrypted payload only for the duration of storage and DB work.", METHOD)

    def test_database_failure_still_removes_written_receipt(self):
        self.assertIn('await _bestEffortDeleteReceiptFile(destination);', METHOD)
        self.assertIn('        rethrow;', METHOD)


if __name__ == '__main__':
    unittest.main()
