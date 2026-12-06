from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()


class AttachmentAddDatabaseAtomicityTests(unittest.TestCase):
    def test_attachment_and_audit_writes_share_one_transaction(self):
        start = SOURCE.index("await database!.transaction((txn) async {", SOURCE.index("Future<void> add("))
        end = SOURCE.index("        });\n      } catch", start)
        block = SOURCE[start:end]
        self.assertIn("txn.insert('transaction_attachments'", block)
        self.assertIn("txn.insert('audit_events'", block)

    def test_both_rows_use_the_same_creation_timestamp(self):
        start = SOURCE.index("await database!.transaction((txn) async {", SOURCE.index("Future<void> add("))
        end = SOURCE.index("        });\n      } catch", start)
        block = SOURCE[start:end]
        self.assertEqual(block.count("'created_at': createdAt"), 1)
        self.assertEqual(block.count("'occurred_at': createdAt"), 1)

    def test_failed_transaction_triggers_receipt_file_cleanup(self):
        start = SOURCE.index("await database!.transaction((txn) async {", SOURCE.index("Future<void> add("))
        end = SOURCE.index("} catch (_) {", start)
        catch_end = SOURCE.index("rethrow;", end)
        self.assertIn("_bestEffortDeleteReceiptFile(destination)", SOURCE[end:catch_end])

    def test_no_non_transactional_attachment_or_audit_insert_in_add(self):
        start = SOURCE.index("Future<void> add(")
        end = SOURCE.index("Future<Uint8List> read(", start)
        block = SOURCE[start:end]
        self.assertNotIn("database!.insert('transaction_attachments'", block)
        self.assertNotIn("database!.insert('audit_events'", block)


if __name__ == '__main__':
    unittest.main()
