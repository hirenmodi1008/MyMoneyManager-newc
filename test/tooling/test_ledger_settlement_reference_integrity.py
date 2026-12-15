import pathlib
import re
import sqlite3
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
LEDGER = ROOT / "lib/features/finance/data/ledger_repository.dart"


def method_block(start, end):
    source = LEDGER.read_text()
    return source[source.index(start):source.index(end, source.index(start))]


class SettlementReferenceIntegrityTests(unittest.TestCase):
    def test_edit_blocks_transaction_shared_by_another_settlement(self):
        block = method_block(
            "Future<void> editSettlement(",
            "Future<void> reverseSettlement(",
        )
        self.assertIn("where: 'transaction_id = ? AND id <> ?'", block)
        self.assertIn("whereArgs: [transactionId, settlementId]", block)
        self.assertIn(
            "Linked finance transaction is referenced by another settlement; edit is blocked.",
            block,
        )
        update = re.search(r"await txn\.update\(\s*'money_transactions'", block)
        self.assertIsNotNone(update)
        self.assertLess(block.index("if (competingLinks.isNotEmpty)"), update.start())

    def test_reversal_blocks_transaction_shared_by_another_settlement(self):
        block = method_block(
            "Future<void> reverseSettlement(",
            "Future<List<Map<String, Object?>>> settlements",
        )
        self.assertIn("where: 'transaction_id = ? AND id <> ?'", block)
        self.assertIn("whereArgs: [originalId, settlementId]", block)
        self.assertIn(
            "Linked finance transaction is referenced by another settlement; reversal is blocked.",
            block,
        )
        self.assertLess(
            block.index("if (competingLinks.isNotEmpty)"),
            block.index("await txn.insert('money_transactions'"),
        )

    def test_duplicate_transaction_reference_is_detectable_in_existing_schema(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
          CREATE TABLE ledger_settlements (
            id TEXT PRIMARY KEY,
            transaction_id TEXT
          );
          INSERT INTO ledger_settlements VALUES ('s1','tx1');
          INSERT INTO ledger_settlements VALUES ('s2','tx1');
        """)
        refs = db.execute("""
          SELECT id FROM ledger_settlements
          WHERE transaction_id = ? AND id <> ? LIMIT 1
        """, ("tx1", "s1")).fetchall()
        self.assertEqual(refs, [('s2',)])

    def test_unique_normal_settlement_references_are_not_blocked(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
          CREATE TABLE ledger_settlements (
            id TEXT PRIMARY KEY,
            transaction_id TEXT
          );
          INSERT INTO ledger_settlements VALUES ('s1','tx1');
          INSERT INTO ledger_settlements VALUES ('s2','tx2');
        """)
        refs = db.execute("""
          SELECT id FROM ledger_settlements
          WHERE transaction_id = ? AND id <> ? LIMIT 1
        """, ("tx1", "s1")).fetchall()
        self.assertEqual(refs, [])


if __name__ == "__main__":
    unittest.main()
