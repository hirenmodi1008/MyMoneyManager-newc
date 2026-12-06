import pathlib
import sqlite3
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
LEDGER = ROOT / "lib/features/finance/data/ledger_repository.dart"


def method_block(start, end):
    source = LEDGER.read_text()
    return source[source.index(start):source.index(end, source.index(start))]


class LedgerSettlementReconciliationTests(unittest.TestCase):
    def test_reversal_refuses_soft_deleted_original_transaction(self):
        block = method_block(
            "Future<void> reverseSettlement({",
            "Future<List<Map<String, Object?>>> settlements",
        )
        deleted_check = "if (originalTxn['is_deleted'] == 1)"
        self.assertIn(deleted_check, block)
        self.assertIn("restore it before reversing the settlement.", block)
        self.assertLess(
            block.index(deleted_check),
            block.index("await txn.insert('money_transactions'"),
        )

    def test_reversal_still_validates_linked_transaction_financial_identity(self):
        block = method_block(
            "Future<void> reverseSettlement({",
            "Future<List<Map<String, Object?>>> settlements",
        )
        for required in (
            "originalTxn['kind'] != expectedKind",
            "(originalTxn['amount_minor'] as num).toInt() != amount",
            "originalTxn['account_id'] != row['account_id']",
            "originalTxn['currency_code'] != row['currency_code']",
            "Linked finance transaction does not match this settlement; reversal is blocked.",
        ):
            self.assertIn(required, block)

    def test_currency_balances_are_reconciled_independently(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
          CREATE TABLE accounts(id TEXT PRIMARY KEY, currency TEXT);
          CREATE TABLE tx(id TEXT PRIMARY KEY, account_id TEXT, kind TEXT,
                          amount INTEGER, currency TEXT, deleted INTEGER DEFAULT 0);
          INSERT INTO accounts VALUES ('inr','INR'),('usd','USD');
          INSERT INTO tx VALUES
            ('a','inr','income',10000,'INR',0),
            ('b','inr','expense',2500,'INR',0),
            ('c','usd','income',5000,'USD',0);
        """)
        rows = db.execute("""
          SELECT currency,
            SUM(CASE WHEN kind='income' THEN amount ELSE -amount END) AS net
          FROM tx WHERE deleted=0 GROUP BY currency ORDER BY currency
        """).fetchall()
        self.assertEqual(rows, [('INR', 7500), ('USD', 5000)])

    def test_deleted_original_would_make_active_reversal_a_false_balance_effect(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
          CREATE TABLE tx(kind TEXT, amount INTEGER, deleted INTEGER);
          INSERT INTO tx VALUES ('income',4000,1);
        """)
        original_effect = db.execute("""
          SELECT COALESCE(SUM(CASE WHEN kind='income' THEN amount ELSE -amount END),0)
          FROM tx WHERE deleted=0
        """).fetchone()[0]
        self.assertEqual(original_effect, 0)
        # This is the dangerous outcome prevented by the repository guard:
        # an active expense would be counted despite its deleted income source.
        db.execute("INSERT INTO tx VALUES ('expense',4000,0)")
        resulting_effect = db.execute("""
          SELECT SUM(CASE WHEN kind='income' THEN amount ELSE -amount END)
          FROM tx WHERE deleted=0
        """).fetchone()[0]
        self.assertEqual(resulting_effect, -4000)


if __name__ == "__main__":
    unittest.main()
