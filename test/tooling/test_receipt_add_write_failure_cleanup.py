from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
ADD_START = SOURCE.index('Future<void> add({')
ADD_END = SOURCE.index('Future<Uint8List> read(', ADD_START)
ADD = SOURCE[ADD_START:ADD_END]
HELPER_START = SOURCE.index('Future<void> _bestEffortDeleteReceiptFile(')
HELPER_END = SOURCE.index('Future<void> _ensureRealReceiptDirectory(', HELPER_START)
HELPER = SOURCE[HELPER_START:HELPER_END]


class ReceiptAddWriteFailureCleanupTests(unittest.TestCase):
    def test_failed_write_invokes_partial_file_cleanup_before_rethrow(self):
        write = ADD.index('await destination.writeAsBytes(payload, flush: true);')
        catch = ADD.index('} catch (_) {', write)
        cleanup = ADD.index('await _bestEffortDeleteReceiptFile(destination);', catch)
        rethrow = ADD.index('rethrow;', cleanup)
        self.assertLess(write, catch)
        self.assertLess(catch, cleanup)
        self.assertLess(cleanup, rethrow)

    def test_database_failure_uses_same_cleanup_helper(self):
        insert = ADD.index("await database!.transaction((txn) async {")
        catch = ADD.index('} catch (_) {', insert)
        cleanup = ADD.index('await _bestEffortDeleteReceiptFile(destination);', catch)
        self.assertLess(insert, catch)
        self.assertLess(catch, cleanup)

    def test_cleanup_checks_leaf_without_following_links(self):
        self.assertIn('FileSystemEntity.type(validated.path, followLinks: false)', HELPER)
        self.assertIn('FileSystemEntityType.file', HELPER)
        self.assertIn('await validated.delete();', HELPER)

    def test_cleanup_failure_does_not_replace_original_error(self):
        self.assertIn('} catch (_) {', HELPER)
        self.assertIn('// Preserve the original write/database error; cleanup is best-effort.', HELPER)


if __name__ == '__main__':
    unittest.main()
