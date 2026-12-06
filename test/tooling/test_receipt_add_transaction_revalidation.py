from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
ADD_START = SOURCE.index('Future<void> add({')
ADD_END = SOURCE.index('Future<Uint8List> read(', ADD_START)
ADD = SOURCE[ADD_START:ADD_END]


class ReceiptAddTransactionRevalidationTests(unittest.TestCase):
    def test_active_transaction_is_rechecked_inside_write_transaction(self):
        transaction = ADD.index('await database!.transaction((txn) async {')
        revalidation = ADD.index("final activeTransaction = await txn.query(\n            'money_transactions'", transaction)
        attachment_insert = ADD.index("await txn.insert('transaction_attachments'", transaction)
        self.assertLess(transaction, revalidation)
        self.assertLess(revalidation, attachment_insert)

    def test_revalidation_uses_active_transaction_predicate(self):
        self.assertIn("where: 'id = ? AND is_deleted = 0'", ADD)
        self.assertIn('whereArgs: [transactionId]', ADD)
        self.assertIn('limit: 1', ADD)

    def test_missing_or_soft_deleted_transaction_aborts_both_inserts(self):
        guard = ADD.index('if (activeTransaction.isEmpty)')
        failure = ADD.index("throw StateError('Active transaction no longer exists.')", guard)
        attachment_insert = ADD.index("await txn.insert('transaction_attachments'", failure)
        audit_insert = ADD.index("await txn.insert('audit_events'", attachment_insert)
        self.assertLess(guard, failure)
        self.assertLess(failure, attachment_insert)
        self.assertLess(attachment_insert, audit_insert)

    def test_failed_revalidation_flows_to_receipt_file_cleanup(self):
        transaction = ADD.index('await database!.transaction((txn) async {')
        transaction_catch = ADD.index('} catch (_) {', transaction)
        cleanup = ADD.index('await _bestEffortDeleteReceiptFile(destination);', transaction_catch)
        rethrow = ADD.index('rethrow;', cleanup)
        self.assertLess(transaction, transaction_catch)
        self.assertLess(transaction_catch, cleanup)
        self.assertLess(cleanup, rethrow)


if __name__ == '__main__':
    unittest.main()
