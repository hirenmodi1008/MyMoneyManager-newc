from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
DASHBOARD = ROOT / "lib/features/dashboard/presentation/dashboard_screen.dart"
REPORTS = ROOT / "lib/features/finance/presentation/reports_screen.dart"
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"


class DashboardCurrencyAccountBreakdownTests(unittest.TestCase):
    def test_dashboard_keeps_balance_totals_grouped_by_currency(self):
        source = DASHBOARD.read_text()
        self.assertIn("balances[balance.currencyCode]", source)
        self.assertIn("_money(e.value, e.key)", source)
        self.assertIn("No currency conversion is applied.", source)

    def test_dashboard_exposes_each_account_balance(self):
        source = DASHBOARD.read_text()
        self.assertIn("List<AccountBalance> _accountBalances", source)
        self.assertIn("_accountBalances = accountBalances", source)
        self.assertIn("accountBalance.currentBalanceMinor", source)
        self.assertIn("accountBalance.currencyCode", source)

    def test_recent_transaction_uses_its_saved_currency(self):
        source = DASHBOARD.read_text()
        self.assertIn("(row['currency_code'] as String?) ?? 'INR'", source)
        self.assertIn("(row['amount_minor'] as num).toInt(),", source)

    def test_repository_reports_cashflow_separately_by_currency(self):
        source = REPOSITORY.read_text()
        self.assertIn("GROUP BY currency_code", source)
        self.assertIn("row['currency_code'] as String", source)

    def test_reports_render_currency_specific_cards(self):
        source = REPORTS.read_text()
        self.assertIn("for (final entry in _totalsByCurrency.entries)", source)
        self.assertIn("currency: entry.key", source)


if __name__ == "__main__":
    unittest.main()
