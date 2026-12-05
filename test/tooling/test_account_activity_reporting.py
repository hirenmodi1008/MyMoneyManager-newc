from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"
ACCOUNTS = ROOT / "lib/features/finance/presentation/accounts_screen.dart"
REPORTS = ROOT / "lib/features/finance/presentation/reports_screen.dart"
STRINGS = ROOT / "lib/core/localization/app_strings.dart"


class AccountActivityReportingTests(unittest.TestCase):
    def test_account_activity_query_uses_selected_utc_range(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency")
        end = source.index("Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency", start)
        query = source[start:end]
        self.assertIn("t.occurred_at >= ?", query)
        self.assertIn("t.occurred_at < ?", query)
        self.assertIn("GROUP BY a.id, a.name, a.currency_code", query)
        self.assertIn("ORDER BY a.currency_code", query)

    def test_account_activity_keeps_transfers_separate(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency")
        end = source.index("Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency", start)
        query = source[start:end]
        self.assertIn("THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor", query)
        self.assertIn("THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor", query)
        self.assertIn("t.currency_code = a.currency_code", query)

    def test_account_screen_shows_balance_reconciliation_components(self):
        source = ACCOUNTS.read_text()
        for field in ("openingBalanceMinor", "incomeMinor", "expenseMinor",
                      "transferInMinor", "transferOutMinor", "currentBalanceMinor"):
            self.assertIn(field, source)
        self.assertIn("final absolute = minor.abs()", source)

    def test_reports_load_and_display_account_activity(self):
        source = REPORTS.read_text()
        self.assertIn("accountActivityTotalsByCurrency", source)
        self.assertIn("_accountActivity = accountActivity", source)
        self.assertIn("activity['account_name']", source)
        self.assertIn("activity['currency_code']", source)
        self.assertIn("'account_activity'", source)
        self.assertIn("('transfer_in'", source)
        self.assertIn("('transfer_out'", source)

    def test_new_labels_have_gujarati_and_hindi_translations(self):
        source = STRINGS.read_text()
        for key in ("'Account activity'", "'Transfer in'", "'Transfer out'", "'Transactions'"):
            self.assertGreaterEqual(source.count(key), 2)


if __name__ == "__main__":
    unittest.main()
