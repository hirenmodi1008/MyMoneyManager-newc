import re
import sqlite3
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"
SCREEN = ROOT / "lib/features/finance/presentation/transaction_bin_screen.dart"


class TransactionBinSearchAndDeletedAtTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.repository = REPOSITORY.read_text(encoding="utf-8")
        start = cls.repository.index("Future<List<Map<String, Object?>>> listDeleted(")
        end = cls.repository.index("Future<void> restore(", start)
        cls.method = cls.repository[start:end]
        match = re.search(r"return database\.rawQuery\('''(.*?)'''", cls.method, re.S)
        if not match:
            raise AssertionError("Could not extract exact Bin query from repository")
        cls.sql = match.group(1)

    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.db.executescript("""
            CREATE TABLE accounts (id TEXT PRIMARY KEY, name TEXT);
            CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT);
            CREATE TABLE money_transactions (
              id TEXT PRIMARY KEY, note TEXT, kind TEXT, amount_minor INTEGER,
              currency_code TEXT, account_id TEXT, destination_account_id TEXT,
              category_id TEXT, counterparty_name TEXT, reference_code TEXT,
              occurred_at TEXT, created_at TEXT, updated_at TEXT, is_deleted INTEGER
            );
            CREATE TABLE audit_events (
              id TEXT PRIMARY KEY, entity_type TEXT, entity_id TEXT,
              action TEXT, occurred_at TEXT
            );
            INSERT INTO accounts VALUES ('cash', 'Cash Wallet');
            INSERT INTO accounts VALUES ('bank', 'Main Bank');
            INSERT INTO categories VALUES ('food', 'Food & Dining');
            INSERT INTO money_transactions VALUES
              ('t1','Lunch payment','expense',12500,'INR','cash',NULL,'food','Cafe One','ref-a','2026-12-01','2026-12-01','2026-12-05',1),
              ('t2','Salary credit','income',500000,'INR','bank',NULL,NULL,'Employer','ref-b','2026-11-30','2026-11-30','2026-12-04',1),
              ('t3','Monthly transfer','transfer',250000,'INR','cash','bank',NULL,NULL,'ref-c','2026-11-29','2026-11-29','2026-12-03',1),
              ('t4','Active expense','expense',999,'INR','cash',NULL,'food',NULL,NULL,'2026-12-02','2026-12-02','2026-12-02',0);
            INSERT INTO audit_events VALUES
              ('a1','transaction','t1','soft_deleted','2026-12-04T10:00:00Z'),
              ('a2','transaction','t1','restored','2026-12-04T11:00:00Z'),
              ('a3','transaction','t1','soft_deleted','2026-12-05T10:00:00Z'),
              ('a4','transaction','t2','soft_deleted','2026-12-04T09:00:00Z'),
              ('a5','transaction','t3','soft_deleted','2026-12-03T09:00:00Z');
        """)

    def tearDown(self):
        self.db.close()

    def _query(self, term="", limit=5000):
        lowered = term.strip().lower()
        pattern = f"%{lowered}%"
        args = [lowered] + [pattern] * 9 + [limit]
        return self.db.execute(self.sql, args).fetchall()

    def test_deleted_rows_are_ordered_by_latest_deletion_time(self):
        rows = self._query()
        self.assertEqual(["t1", "t2", "t3"], [row[0] for row in rows])
        self.assertEqual("2026-12-05T10:00:00Z", rows[0][-1])

    def test_search_matches_note_kind_amount_account_category_and_counterparty(self):
        expected = {
            "lunch": ["t1"],
            "salary": ["t2"],
            "250000": ["t3"],
            "cash wallet": ["t1", "t3"],
            "food & dining": ["t1"],
            "employer": ["t2"],
            "transfer": ["t3"],
        }
        for term, transaction_ids in expected.items():
            self.assertEqual(transaction_ids, [row[0] for row in self._query(term)])

    def test_active_transactions_never_appear_in_bin_search(self):
        self.assertNotIn("t4", [row[0] for row in self._query("active expense")])

    def test_limit_is_applied_after_search(self):
        self.assertEqual(["t1"], [row[0] for row in self._query("INR", limit=1)])

    def test_screen_uses_database_search_deleted_at_and_custom_date_format(self):
        screen = SCREEN.read_text(encoding="utf-8")
        self.assertIn("listDeleted(query: requestedSearch)", screen.replace("", ""))
        self.assertIn("Search deleted transactions", screen)
        self.assertIn("'Deleted: ${DateFormatPreferences.format(deletedAt, _datePattern)}'", screen)
        self.assertIn("No matching deleted transactions", screen)
        self.assertIn("generation != _loadGeneration", screen)


if __name__ == "__main__":
    unittest.main()
