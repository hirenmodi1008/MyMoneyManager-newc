from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()


class AttachmentRemoveDatabaseAtomicityTests(unittest.TestCase):
    def test_attachment_delete_and_audit_insert_share_transaction(self):
        start = SOURCE.index("Future<void> remove(")
        end = SOURCE.index("/// Best-effort cleanup", start)
        block = SOURCE[start:end]
        transaction_start = block.index("database!.transaction((txn) async {")
        transaction_end = block.index("});", transaction_start)
        transaction = block[transaction_start:transaction_end]
        self.assertIn("txn.delete(\n        'transaction_attachments'", transaction)
        self.assertIn("txn.insert('audit_events'", transaction)

    def test_audit_insert_failure_occurs_before_receipt_file_cleanup(self):
        start = SOURCE.index("Future<void> remove(")
        end = SOURCE.index("/// Best-effort cleanup", start)
        block = SOURCE[start:end]
        self.assertLess(block.index("txn.insert('audit_events'"), block.index("_bestEffortDeleteReceiptFile(file)"))

    def test_no_non_transactional_attachment_delete_or_audit_insert(self):
        start = SOURCE.index("Future<void> remove(")
        end = SOURCE.index("/// Best-effort cleanup", start)
        block = SOURCE[start:end]
        self.assertNotIn("database!.delete('transaction_attachments'", block)
        self.assertNotIn("database!.insert('audit_events'", block)

    def test_zero_deleted_rows_skip_audit_and_file_cleanup(self):
        start = SOURCE.index("Future<void> remove(")
        end = SOURCE.index("/// Best-effort cleanup", start)
        block = SOURCE[start:end]
        self.assertIn("if (deletedCount == 0) return false;", block)
        self.assertIn("if (!removed) return;", block)

    def test_delete_revalidates_preflight_transaction_and_receipt_path(self):
        start = SOURCE.index("Future<void> remove(")
        end = SOURCE.index("/// Best-effort cleanup", start)
        block = SOURCE[start:end]
        self.assertIn(
            "where: 'id = ? AND transaction_id = ? AND encrypted_relative_path = ?',",
            block,
        )
        self.assertIn("whereArgs: [attachmentId, transactionId, relative]", block)

    def test_stale_preflight_row_skips_audit_and_file_cleanup(self):
        start = SOURCE.index("Future<void> remove(")
        end = SOURCE.index("/// Best-effort cleanup", start)
        block = SOURCE[start:end]
        self.assertLess(block.index("if (deletedCount == 0) return false;"), block.index("txn.insert('audit_events'"))
        self.assertLess(block.index("if (!removed) return;"), block.index("_bestEffortDeleteReceiptFile(file)"))


if __name__ == '__main__':
    unittest.main()
