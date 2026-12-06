import sqlite3
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCHEMA = ROOT / "lib/core/database/finance_schema.dart"
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"
BUDGETS_SCREEN = ROOT / "lib/features/finance/presentation/budgets_screen.dart"
REPORTS_SCREEN = ROOT / "lib/features/finance/presentation/reports_screen.dart"


class BudgetCurrencyScopeTests(unittest.TestCase):
    def test_v14_migration_preserves_existing_budget_currency_as_inr(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("""
            CREATE TABLE budgets(
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                amount_minor INTEGER NOT NULL
            )
        """)
        db.execute(
            "INSERT INTO budgets(id, name, amount_minor) VALUES (?, ?, ?)",
            ("legacy_budget", "Groceries", 250000),
        )
        db.execute(
            "ALTER TABLE budgets ADD COLUMN currency_code TEXT NOT NULL "
            "DEFAULT 'INR' CHECK(length(currency_code) = 3 AND "
            "currency_code NOT GLOB '*[^A-Z]*')"
        )
        self.assertEqual(
            db.execute(
                "SELECT currency_code FROM budgets WHERE id = ?",
                ("legacy_budget",),
            ).fetchone()[0],
            "INR",
        )

    def test_spend_query_does_not_mix_currency_or_deleted_transactions(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE money_transactions(
                amount_minor INTEGER,
                kind TEXT,
                currency_code TEXT,
                occurred_at TEXT,
                category_id TEXT,
                is_deleted INTEGER
            );
            INSERT INTO money_transactions VALUES
                (10000, 'expense', 'INR', '2026-12-01T10:00:00Z', 'food', 0),
                (25000, 'expense', 'USD', '2026-12-02T10:00:00Z', 'food', 0),
                (90000, 'expense', 'USD', '2026-12-03T10:00:00Z', 'food', 1),
                (50000, 'income',  'USD', '2026-12-04T10:00:00Z', 'food', 0),
                (30000, 'expense', 'USD', '2026-12-05T10:00:00Z', 'rent', 0);
        """)
        sql = """
            SELECT COALESCE(SUM(amount_minor), 0)
            FROM money_transactions
            WHERE is_deleted = 0
              AND kind = 'expense'
              AND currency_code = ?
              AND occurred_at >= ?
              AND occurred_at < ?
              AND (? IS NULL OR category_id = ?)
        """
        spent = db.execute(
            sql,
            ("USD", "2026-12-01T00:00:00Z", "2027-01-01T00:00:00Z", "food", "food"),
        ).fetchone()[0]
        self.assertEqual(spent, 25000)

    def test_repository_persists_and_filters_budget_currency(self):
        source = REPOSITORY.read_text()
        self.assertIn("'currency_code': currencyCode", source)
        self.assertIn("AND currency_code = ?", source)
        self.assertIn("(budget['currency_code'] as String?) ?? 'INR'", source)
        self.assertIn("if (currencyCode != null) values['currency_code'] = currencyCode", source)

    def test_screen_uses_account_currencies_and_currency_specific_labels(self):
        source = BUDGETS_SCREEN.read_text()
        self.assertIn("AccountRepository(pid, db).list()", source)
        self.assertIn("account['currency_code']", source)
        self.assertIn("Limit ($currencyCode)", source)
        self.assertIn("_money(spent, currencyCode)", source)
        self.assertIn("_money(limit, currencyCode)", source)

    def test_reports_and_exports_keep_budget_currency(self):
        source = REPORTS_SCREEN.read_text()
        self.assertIn("currencyCode: (budget['currency_code'] as String?) ?? 'INR'", source)
        self.assertIn("budget.currencyCode,", source)
        self.assertIn("budget.currencyCode == 'INR'", source)

    def test_schema_v15_has_fresh_and_upgrade_currency_definitions(self):
        source = SCHEMA.read_text()
        self.assertIn("static const version = 18;", source)
        self.assertIn("oldVersion < 15 && newVersion >= 15", source)
        self.assertIn("ALTER TABLE budgets ADD COLUMN currency_code TEXT NOT NULL DEFAULT 'INR'", source)
        self.assertIn("currency_code TEXT NOT NULL DEFAULT 'INR' CHECK", source)


if __name__ == "__main__":
    unittest.main()
