import pathlib
import re
import sqlite3
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"


def dart_sql(method_name, next_method_name=None):
    source = REPOSITORY.read_text()
    start = source.index(method_name)
    end = source.index(next_method_name, start) if next_method_name else len(source)
    method = source[start:end]
    match = re.search(r"\x27\x27\x27(.*?)\x27\x27\x27", method, re.S)
    if not match:
        raise AssertionError(f"No SQL literal found in {method_name}")
    return match.group(1)


class FinancialSummaryConsistencyTests(unittest.TestCase):
    def test_all_balances_query_reconciles_opening_activity_and_transfers(self):
        sql = dart_sql("Future<List<AccountBalance>> allBalances()")
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript('''
            CREATE TABLE accounts (
              id TEXT PRIMARY KEY, name TEXT, currency_code TEXT,
              opening_balance_minor INTEGER, is_archived INTEGER
            );
            CREATE TABLE money_transactions (
              id TEXT PRIMARY KEY, kind TEXT, amount_minor INTEGER,
              currency_code TEXT, account_id TEXT, destination_account_id TEXT, is_deleted INTEGER
            );
            INSERT INTO accounts VALUES
              ('a','Cash','INR',1000,0),
              ('b','Bank','INR',300,0),
              ('arch','Old','INR',99,1);
            INSERT INTO money_transactions VALUES
              ('i','income',500,'INR','a',NULL,0),
              ('e','expense',120,'INR','a',NULL,0),
              ('t1','transfer',200,'INR','a','b',0),
              ('t2','transfer',50,'INR','b','a',0),
              ('deleted','income',900,'INR','a',NULL,1),
              ('old','income',100,'INR','arch',NULL,0);
        ''')
        rows = db.execute(sql).fetchall()
        by_id = {row[0]: row for row in rows}
        self.assertEqual(by_id['a'][3:], (500, 120, 50, 200))
        single_sql = dart_sql(
            "Future<AccountBalance> balance(",
            "Future<List<AccountBalance>> allBalances()",
        )
        single_a = db.execute(single_sql, ('a',)).fetchone()
        self.assertEqual(by_id['a'][3:], single_a[3:])
        self.assertEqual(1000 + 500 - 120 + 50 - 200, 1230)
        self.assertEqual(by_id['b'][3:], (0, 0, 200, 50))
        self.assertEqual(300 + 200 - 50, 450)
        self.assertNotIn('arch', by_id)

    def test_dashboard_and_reports_use_same_monthly_cashflow_repository(self):
        dashboard = (ROOT / "lib/features/dashboard/presentation/dashboard_screen.dart").read_text()
        reports = (ROOT / "lib/features/finance/presentation/reports_screen.dart").read_text()
        repository = REPOSITORY.read_text()
        self.assertIn("txnRepo.cashFlowTotalsByCurrency(", dashboard)
        self.assertIn("transactionRepository.cashFlowTotalsByCurrency(", reports)
        self.assertIn("COUNT(CASE WHEN kind = 'income' THEN 1 END)", repository)
        self.assertIn("COUNT(CASE WHEN kind = 'expense' THEN 1 END)", repository)

    def test_reports_use_shared_expense_category_aggregation(self):
        reports = (ROOT / "lib/features/finance/presentation/reports_screen.dart").read_text()
        repository = REPOSITORY.read_text()
        self.assertIn("transactionRepository.expenseCategoryTotalsByCurrency(", reports)
        self.assertIn("WHERE t.is_deleted = 0", repository)
        self.assertIn("AND t.kind = 'expense'", repository)
        self.assertIn("COALESCE(c.name, 'Uncategorised')", repository)

    def test_dashboard_uses_batched_account_balances(self):
        dashboard = (ROOT / "lib/features/dashboard/presentation/dashboard_screen.dart").read_text()
        repository = REPOSITORY.read_text()
        self.assertIn("accountRepo.allBalances()", dashboard)
        self.assertIn("Future<List<AccountBalance>> allBalances()", repository)
        self.assertIn("t.is_deleted = 0", repository)
        self.assertIn("a.is_archived = 0", repository)



    def test_monthly_cashflow_sql_excludes_transfers_and_deleted_rows_per_currency(self):
        sql = dart_sql(
            "Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency(",
            "Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency(",
        )
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("""CREATE TABLE money_transactions (
            currency_code TEXT, kind TEXT, amount_minor INTEGER,
            is_deleted INTEGER, occurred_at TEXT
        )""")
        db.executemany("INSERT INTO money_transactions VALUES (?,?,?,?,?)", [
            ("INR", "income", 500, 0, "2026-12-02T10:00:00Z"),
            ("INR", "expense", 120, 0, "2026-12-03T10:00:00Z"),
            ("INR", "transfer", 200, 0, "2026-12-03T11:00:00Z"),
            ("INR", "income", 900, 1, "2026-12-03T12:00:00Z"),
            ("USD", "income", 300, 0, "2026-12-03T12:00:00Z"),
        ])
        rows = db.execute(
            sql, ("2026-12-01T00:00:00Z", "2027-01-01T00:00:00Z")
        ).fetchall()
        values = {row[0]: row[1:] for row in rows}
        self.assertEqual(values["INR"], (500, 120, 1, 1))
        self.assertEqual(values["USD"], (300, 0, 1, 0))

    def test_expense_category_sql_keeps_uncategorised_and_excludes_deleted(self):
        sql = dart_sql(
            "Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency(",
            "Future<Map<String, int>> cashFlowTotals(",
        )
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE categories (id TEXT, name TEXT);
            CREATE TABLE money_transactions (
              currency_code TEXT, category_id TEXT, amount_minor INTEGER,
              is_deleted INTEGER, kind TEXT, occurred_at TEXT
            );
            INSERT INTO categories VALUES ('food','Food');
            INSERT INTO money_transactions VALUES
              ('INR','food',200,0,'expense','2026-12-02T10:00:00Z'),
              ('INR',NULL,75,0,'expense','2026-12-02T11:00:00Z'),
              ('INR','food',500,1,'expense','2026-12-02T12:00:00Z'),
              ('INR','food',999,0,'income','2026-12-02T13:00:00Z');
        """)
        rows = db.execute(
            sql, ("2026-12-01T00:00:00Z", "2027-01-01T00:00:00Z")
        ).fetchall()
        by_name = {row[2]: (row[3], row[4]) for row in rows}
        self.assertEqual(by_name["Food"], (200, 1))
        self.assertEqual(by_name["Uncategorised"], (75, 1))

if __name__ == "__main__":
    unittest.main()
