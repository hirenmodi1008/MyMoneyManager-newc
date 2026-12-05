import pathlib
import re
import sqlite3
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
FINANCE = ROOT / "lib/features/finance/data/finance_repositories.dart"
LEDGER = ROOT / "lib/features/finance/data/ledger_repository.dart"


def method_sql(source, method, next_method):
    text = source.read_text()
    start = text.index(method)
    end = text.index(next_method, start)
    block = text[start:end]
    marker = "'" * 3
    pattern = r"rawQuery\(" + re.escape(marker) + r"(.*?)" + re.escape(marker)
    match = re.search(pattern, block, re.S)
    if not match:
        raise AssertionError(f"Could not extract SQL for {method}")
    return match.group(1)


def balance_fixture():
    db = sqlite3.connect(":memory:")
    db.row_factory = sqlite3.Row
    db.executescript("""
      CREATE TABLE accounts(
        id TEXT PRIMARY KEY, name TEXT, currency_code TEXT,
        opening_balance_minor INTEGER, is_archived INTEGER DEFAULT 0
      );
      CREATE TABLE money_transactions(
        id TEXT PRIMARY KEY, kind TEXT, amount_minor INTEGER,
        currency_code TEXT, account_id TEXT, destination_account_id TEXT,
        category_id TEXT, occurred_at TEXT, is_deleted INTEGER DEFAULT 0
      );
      INSERT INTO accounts VALUES
        ('cash','Cash','INR',10000,0),
        ('bank','Bank','INR',50000,0),
        ('usd','Dollar wallet','USD',2000,0),
        ('archived','Old','INR',9000,1);
      INSERT INTO money_transactions VALUES
        ('inc','income',5000,'INR','cash',NULL,NULL,'2026-01-05',0),
        ('exp','expense',1200,'INR','cash',NULL,'food','2026-01-06',0),
        ('transfer','transfer',3000,'INR','cash','bank',NULL,'2026-01-07',0),
        ('deleted','income',7000,'INR','cash',NULL,NULL,'2026-01-08',1),
        ('usd_inc','income',800,'USD','usd',NULL,NULL,'2026-01-09',0);
    """)
    return db


class FinancialWorkflowRegressionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.single_balance = method_sql(FINANCE, "balance(String accountId)", "Future<List<AccountBalance>> allBalances")
        cls.all_balances = method_sql(FINANCE, "allBalances() async", "Future<void> rename")
        cls.cashflow = method_sql(FINANCE, "cashFlowTotalsByCurrency({", "Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency")
        finance_source = FINANCE.read_text()
        budget_start = finance_source.index("Future<int> spentMinor(")
        budget_end = finance_source.index("Future<void> updateDetails(", budget_start)
        budget_block = finance_source[budget_start:budget_end]
        cls.budget_spent = re.search(r'rawQuery\(\s*"""(.*?)"""', budget_block, re.S).group(1)
        cls.expense_categories = method_sql(FINANCE, "expenseCategoryTotalsByCurrency({", "Future<Map<String, int>> cashFlowTotals(")
        cls.ledger_source = LEDGER.read_text()

    def test_single_account_balance_matches_batched_query_for_every_active_account(self):
        db = balance_fixture()
        self.addCleanup(db.close)
        rows = db.execute(self.all_balances).fetchall()
        batch = {row["account_id"]: tuple(row) for row in rows}
        for account_id in ("cash", "bank", "usd"):
            single = db.execute(self.single_balance, (account_id,)).fetchone()
            self.assertEqual(tuple(single), batch[account_id])

    def test_account_balance_queries_exclude_cross_currency_corruption(self):
        db = balance_fixture()
        self.addCleanup(db.close)
        db.execute("INSERT INTO money_transactions VALUES ('corrupt_currency','income',9900,'USD','cash',NULL,NULL,'2026-01-10',0)")
        single = db.execute(self.single_balance, ("cash",)).fetchone()
        batch = {
            row["account_id"]: row
            for row in db.execute(self.all_balances).fetchall()
        }["cash"]
        # The intentionally corrupted USD row references an INR account.
        # Neither account balance query may add unlike minor units together.
        self.assertEqual(single["income_minor"], 5000)
        self.assertEqual(batch["income_minor"], 5000)
        self.assertEqual(single["currency_code"], "INR")
        self.assertEqual(batch["currency_code"], "INR")

    def test_income_edit_delete_restore_recalculates_balance_without_duplicate_effect(self):
        db = balance_fixture()
        self.addCleanup(db.close)
        def balance():
            row = db.execute(self.single_balance, ("cash",)).fetchone()
            return row["opening_balance_minor"] + row["income_minor"] - row["expense_minor"] + row["transfer_in_minor"] - row["transfer_out_minor"]
        self.assertEqual(balance(), 10800)
        db.execute("UPDATE money_transactions SET amount_minor=6500 WHERE id='inc'")
        self.assertEqual(balance(), 12300)
        db.execute("UPDATE money_transactions SET is_deleted=1 WHERE id='inc'")
        self.assertEqual(balance(), 5800)
        db.execute("UPDATE money_transactions SET is_deleted=0 WHERE id='inc'")
        self.assertEqual(balance(), 12300)
        self.assertEqual(db.execute("SELECT COUNT(*) FROM money_transactions WHERE id='inc'").fetchone()[0], 1)

    def test_expense_edit_delete_restore_changes_balance_correctly(self):
        db = balance_fixture()
        self.addCleanup(db.close)
        def balance():
            r = db.execute(self.single_balance, ("cash",)).fetchone()
            return r["opening_balance_minor"] + r["income_minor"] - r["expense_minor"] - r["transfer_out_minor"] + r["transfer_in_minor"]
        self.assertEqual(balance(), 10800)
        db.execute("UPDATE money_transactions SET amount_minor=2000 WHERE id='exp'")
        self.assertEqual(balance(), 10000)
        db.execute("UPDATE money_transactions SET is_deleted=1 WHERE id='exp'")
        self.assertEqual(balance(), 12000)
        db.execute("UPDATE money_transactions SET is_deleted=0 WHERE id='exp'")
        self.assertEqual(balance(), 10000)

    def test_transfer_moves_value_without_changing_combined_balance(self):
        db = balance_fixture()
        self.addCleanup(db.close)
        def balance(account):
            r = db.execute(self.single_balance, (account,)).fetchone()
            return r["opening_balance_minor"] + r["income_minor"] - r["expense_minor"] + r["transfer_in_minor"] - r["transfer_out_minor"]
        before = (balance("cash"), balance("bank"))
        self.assertEqual(before, (10800, 53000))
        db.execute("UPDATE money_transactions SET amount_minor=4500 WHERE id='transfer'")
        after = (balance("cash"), balance("bank"))
        self.assertEqual(after, (9300, 54500))
        self.assertEqual(sum(before), sum(after))

    def test_soft_deleted_transfer_has_no_effect_on_either_account(self):
        db = balance_fixture()
        self.addCleanup(db.close)
        db.execute("UPDATE money_transactions SET is_deleted=1 WHERE id='transfer'")
        def balance(account):
            r = db.execute(self.single_balance, (account,)).fetchone()
            return r["opening_balance_minor"] + r["income_minor"] - r["expense_minor"] + r["transfer_in_minor"] - r["transfer_out_minor"]
        self.assertEqual(balance("cash"), 13800)
        self.assertEqual(balance("bank"), 50000)

    def test_monthly_cashflow_excludes_transfer_and_deleted_rows(self):
        db = balance_fixture()
        self.addCleanup(db.close)
        rows = db.execute(self.cashflow, ("2026-01-01", "2026-02-01")).fetchall()
        values = {r["currency_code"]: dict(r) for r in rows}
        self.assertEqual(values["INR"]["income_minor"], 5000)
        self.assertEqual(values["INR"]["expense_minor"], 1200)
        self.assertEqual(values["USD"]["income_minor"], 800)
        self.assertNotIn("transfer_minor", values["INR"])

    def test_budget_actual_and_expense_report_reconcile_per_currency(self):
        db = balance_fixture()
        self.addCleanup(db.close)
        db.executescript("""
          CREATE TABLE budgets(
            id TEXT, currency_code TEXT, period_start TEXT, period_end TEXT,
            category_id TEXT
          );
          CREATE TABLE categories(id TEXT, name TEXT);
          INSERT INTO categories VALUES ('food','Food');
          INSERT INTO budgets VALUES ('inr_food','INR','2026-01-01','2026-02-01','food');
          INSERT INTO budgets VALUES ('usd_all','USD','2026-01-01','2026-02-01',NULL);
          UPDATE money_transactions SET category_id='food' WHERE id='exp';
          INSERT INTO money_transactions VALUES
            ('usd_exp','expense',400,'USD','usd',NULL,NULL,'2026-01-11',0);
        """)
        inr_budget = db.execute("SELECT * FROM budgets WHERE id='inr_food'").fetchone()
        usd_budget = db.execute("SELECT * FROM budgets WHERE id='usd_all'").fetchone()
        def budget_args(row):
            return (row["currency_code"], row["period_start"], row["period_end"], row["category_id"], row["category_id"])
        self.assertEqual(db.execute(self.budget_spent, budget_args(inr_budget)).fetchone()[0], 1200)
        self.assertEqual(db.execute(self.budget_spent, budget_args(usd_budget)).fetchone()[0], 400)
        rows = db.execute(self.expense_categories, ("2026-01-01", "2026-02-01")).fetchall()
        totals = {(r[0], r[1]): r[3] for r in rows}
        self.assertEqual(totals[("INR", "food")], 1200)
        self.assertEqual(totals[("USD", None)], 400)

    def test_profile_ownership_guard_is_applied_to_finance_repositories(self):
        source = FINANCE.read_text()
        self.assertIn("assertProfileOwnership(requested: profileId, handle: database)", source)
        for method in (
            "Future<List<FinancialIntegrityFinding>> run()",
            "Future<AccountBalance> balance(String accountId)",
            "Future<List<AccountBalance>> allBalances()",
            "Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency({",
            "Future<int> spentMinor(Map<String, Object?> budget)",
        ):
            start = source.index(method)
            body = source[start:start + 700]
            self.assertIn("ensureOwner();", body, method)

    def test_ledger_reversal_uses_opposite_finance_kind_and_restores_outstanding(self):
        source = self.ledger_source
        start = source.index("reverseSettlement({")
        end = source.index("Future<List<Map<String, Object?>>> settlements", start)
        block = source[start:end]
        self.assertIn("final reverseKind = originalKind == 'income' ? 'expense' : 'income';", block)
        self.assertIn("'is_reversed': 1", block)
        self.assertIn("'settled_minor': settled - amount", block)
        self.assertIn("Linked finance transaction does not match this settlement; reversal is blocked.", block)

    def test_transaction_mutations_are_soft_delete_and_audited(self):
        source = FINANCE.read_text()
        self.assertIn("'is_deleted': 1", source[source.index("Future<void> softDelete"):])
        self.assertIn("'is_deleted': 0", source[source.index("Future<void> restore"):])
        self.assertIn("'action': 'soft_deleted'", source)
        self.assertIn("'action': 'restored'", source)
        edit_start = source.index("updateFinancialDetails({")
        edit_end = source.index("Future<void> updateDetails(", edit_start)
        edit_block = source[edit_start:edit_end]
        self.assertIn("'action': 'financial_details_updated'", edit_block)
        self.assertIn("'amount_minor': amountMinor", edit_block)


if __name__ == "__main__":
    unittest.main()
