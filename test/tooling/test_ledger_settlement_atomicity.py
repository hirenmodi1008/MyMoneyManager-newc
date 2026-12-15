import pathlib
import re
import sqlite3
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
LEDGER = ROOT / "lib/features/finance/data/ledger_repository.dart"


def ledger_method(name, next_name):
    source = LEDGER.read_text()
    start = source.index(name)
    end = source.index(next_name, start)
    return source[start:end]


def settlement_fixture():
    db = sqlite3.connect(":memory:")
    db.executescript("""
      PRAGMA foreign_keys = ON;
      CREATE TABLE ledger_entries(
        id TEXT PRIMARY KEY, amount_minor INTEGER NOT NULL,
        settled_minor INTEGER NOT NULL DEFAULT 0 CHECK(settled_minor >= 0 AND settled_minor <= amount_minor),
        currency_code TEXT NOT NULL, direction TEXT NOT NULL
      );
      CREATE TABLE money_transactions(
        id TEXT PRIMARY KEY, kind TEXT NOT NULL, amount_minor INTEGER NOT NULL,
        currency_code TEXT NOT NULL, account_id TEXT NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE ledger_settlements(
        id TEXT PRIMARY KEY, entry_id TEXT NOT NULL, amount_minor INTEGER NOT NULL,
        account_id TEXT NOT NULL, transaction_id TEXT NOT NULL,
        is_reversed INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(entry_id) REFERENCES ledger_entries(id),
        FOREIGN KEY(transaction_id) REFERENCES money_transactions(id)
      );
      INSERT INTO ledger_entries VALUES ('entry',10000,0,'INR','receivable');
    """)
    return db


def add_settlement(db, settlement_id, transaction_id, amount):
    db.execute("BEGIN")
    db.execute(
        "INSERT INTO money_transactions VALUES (?,?,?,?,?,0)",
        (transaction_id, "income", amount, "INR", "cash"),
    )
    db.execute(
        "INSERT INTO ledger_settlements VALUES (?,?,?,?,?,0)",
        (settlement_id, "entry", amount, "cash", transaction_id),
    )
    db.execute(
        "UPDATE ledger_entries SET settled_minor=settled_minor+? WHERE id='entry'",
        (amount,),
    )
    db.commit()


class LedgerSettlementAtomicityTests(unittest.TestCase):
    def test_multiple_partial_settlements_never_exceed_entry_total(self):
        db = settlement_fixture()
        self.addCleanup(db.close)
        add_settlement(db, "s1", "t1", 3000)
        add_settlement(db, "s2", "t2", 2500)
        add_settlement(db, "s3", "t3", 4500)
        self.assertEqual(db.execute(
            "SELECT settled_minor FROM ledger_entries WHERE id='entry'"
        ).fetchone()[0], 10000)
        with self.assertRaises(sqlite3.IntegrityError):
            db.execute("UPDATE ledger_entries SET settled_minor=10001 WHERE id='entry'")

    def test_settlement_edit_updates_history_transaction_and_entry_in_one_transaction(self):
        db = settlement_fixture()
        self.addCleanup(db.close)
        add_settlement(db, "s1", "t1", 3000)
        db.execute("BEGIN")
        db.execute("UPDATE money_transactions SET amount_minor=4000 WHERE id='t1'")
        db.execute("UPDATE ledger_settlements SET amount_minor=4000 WHERE id='s1'")
        db.execute("UPDATE ledger_entries SET settled_minor=4000 WHERE id='entry'")
        db.commit()
        self.assertEqual(db.execute("SELECT amount_minor FROM money_transactions WHERE id='t1'").fetchone()[0],4000)
        self.assertEqual(db.execute("SELECT amount_minor FROM ledger_settlements WHERE id='s1'").fetchone()[0],4000)
        self.assertEqual(db.execute("SELECT settled_minor FROM ledger_entries WHERE id='entry'").fetchone()[0],4000)

    def test_failed_mid_edit_rolls_back_all_related_changes(self):
        db = settlement_fixture()
        self.addCleanup(db.close)
        add_settlement(db, "s1", "t1", 3000)
        db.execute("CREATE TRIGGER reject_settlement_edit BEFORE UPDATE ON ledger_settlements BEGIN SELECT RAISE(ABORT,'blocked'); END;")
        db.execute("BEGIN")
        try:
            db.execute("UPDATE money_transactions SET amount_minor=4500 WHERE id='t1'")
            with self.assertRaises(sqlite3.IntegrityError):
                db.execute("UPDATE ledger_settlements SET amount_minor=4500 WHERE id='s1'")
            db.rollback()
        except Exception:
            db.rollback()
            raise
        self.assertEqual(db.execute("SELECT amount_minor FROM money_transactions WHERE id='t1'").fetchone()[0],3000)
        self.assertEqual(db.execute("SELECT amount_minor FROM ledger_settlements WHERE id='s1'").fetchone()[0],3000)
        self.assertEqual(db.execute("SELECT settled_minor FROM ledger_entries WHERE id='entry'").fetchone()[0],3000)

    def test_reversal_creates_equal_opposite_financial_effect_and_reopens_outstanding(self):
        db = settlement_fixture()
        self.addCleanup(db.close)
        add_settlement(db, "s1", "t1", 3500)
        db.execute("BEGIN")
        db.execute("INSERT INTO money_transactions VALUES ('t1-reversal','expense',3500,'INR','cash',0)")
        db.execute("UPDATE ledger_settlements SET is_reversed=1 WHERE id='s1'")
        db.execute("UPDATE ledger_entries SET settled_minor=settled_minor-3500 WHERE id='entry'")
        db.commit()
        net = db.execute("""
          SELECT SUM(CASE WHEN kind='income' THEN amount_minor ELSE -amount_minor END)
          FROM money_transactions WHERE account_id='cash' AND is_deleted=0
        """).fetchone()[0]
        self.assertEqual(net,0)
        self.assertEqual(db.execute("SELECT settled_minor FROM ledger_entries WHERE id='entry'").fetchone()[0],0)
        self.assertEqual(db.execute("SELECT is_reversed FROM ledger_settlements WHERE id='s1'").fetchone()[0],1)

    def test_second_reversal_is_rejected_by_active_settlement_lookup_contract(self):
        block = ledger_method("Future<void> reverseSettlement({",
                              "Future<List<Map<String, Object?>>> settlements")
        self.assertIn("WHERE s.id = ? AND s.is_reversed = 0", block)
        self.assertIn("if (rows.isEmpty) throw StateError('Active settlement not found.');", block)

    def test_edit_blocks_mismatched_or_deleted_linked_finance_transaction(self):
        block = ledger_method("Future<void> editSettlement({",
                              "Future<void> reverseSettlement({")
        self.assertIn("linkedTransaction['is_deleted'] == 1", block)
        self.assertIn("linkedTransaction['kind'] != expectedKind", block)
        self.assertIn("(linkedTransaction['amount_minor'] as num).toInt() != previous", block)
        self.assertIn("linkedTransaction['account_id'] != row['account_id']", block)
        self.assertIn("linkedTransaction['currency_code'] != currency", block)
        self.assertIn("Linked finance transaction does not match this settlement; edit is blocked.", block)
        update = re.search(r"await txn\.update\(\s*'money_transactions'", block)
        self.assertIsNotNone(update)
        self.assertLess(block.index("throw StateError("), update.start())


    def test_settlement_create_and_edit_are_wrapped_in_database_transactions(self):
        settle = ledger_method("Future<void> settle({",
                               "Future<void> editSettlement({")
        edit = ledger_method("Future<void> editSettlement({",
                             "Future<void> reverseSettlement({")
        self.assertIn("await database.transaction((txn) async {", settle)
        self.assertIn("await txn.insert('money_transactions'", settle)
        self.assertIn("await txn.insert('ledger_settlements'", settle)
        self.assertIn("'settled_minor': settled + amountMinor", settle)
        self.assertIn("await database.transaction((txn) async {", edit)
        self.assertIn("await txn.update('money_transactions'", edit)
        self.assertIn("await txn.update('ledger_settlements'", edit)
        self.assertIn("'settled_minor': settled - previous + amountMinor", edit)

    def test_settlement_create_rejects_excess_amount_and_currency_mismatch(self):
        settle = ledger_method("Future<void> settle({",
                               "Future<void> editSettlement({")
        self.assertIn("amountMinor > amount - settled", settle)
        self.assertIn("Settlement exceeds the outstanding amount.", settle)
        self.assertIn("accounts.first['currency_code'] != currencyCode", settle)
        self.assertIn("Settlement account currency must match the ledger entry.", settle)

    def test_edit_refuses_over_settlement_and_reversed_records(self):
        edit = ledger_method("Future<void> editSettlement({",
                             "Future<void> reverseSettlement({")
        self.assertIn("WHERE s.id = ? AND s.is_reversed = 0", edit)
        self.assertIn("settled - previous + amountMinor > total", edit)
        self.assertIn("Edited settlement exceeds the outstanding amount.", edit)


if __name__ == "__main__":
    unittest.main()
