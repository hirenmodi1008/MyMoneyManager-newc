from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
DASHBOARD = ROOT / "lib/features/dashboard/presentation/dashboard_screen.dart"


class DashboardMonthlyCashflowNavigationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = DASHBOARD.read_text(encoding="utf-8")

    def test_dashboard_defaults_to_current_calendar_month(self):
        self.assertIn(
            "DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month)",
            self.source,
        )

    def test_month_navigation_loads_selected_calendar_range(self):
        self.assertIn("DateTime(_selectedMonth.year, _selectedMonth.month)", self.source)
        self.assertIn("DateTime(_selectedMonth.year, _selectedMonth.month + 1)", self.source)
        self.assertIn("Future<void> _changeMonth(int offset)", self.source)
        self.assertIn("await _load()", self.source)
        self.assertIn("DateFormat('MMMM yyyy', Localizations.localeOf(context).toLanguageTag()).format(_selectedMonth)", self.source)

    def test_future_month_navigation_is_blocked(self):
        self.assertIn("if (next.isAfter(current)) return;", self.source)
        self.assertIn("onPressed: _selectedMonth.year == DateTime.now().year", self.source)

    def test_net_cash_flow_is_income_minus_expense_per_currency(self):
        self.assertIn("(totals['income_minor'] ?? 0) -", self.source)
        self.assertIn("(totals['expense_minor'] ?? 0)", self.source)
        self.assertIn("_money(net, currency)", self.source)

    def test_transfers_are_excluded_from_cash_flow_explanation(self):
        self.assertIn("Transfers are excluded.", self.source)
        self.assertIn("label: 'Net cash flow for", self.source)


if __name__ == "__main__":
    unittest.main()
