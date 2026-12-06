from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class Milestone169BudgetReportExportTests(unittest.TestCase):
    def test_report_csv_includes_each_monthly_trend_metric(self):
        source = (ROOT / "lib/features/finance/presentation/reports_screen.dart").read_text()
        self.assertIn("'monthly_trend'", source)
        self.assertIn("('income', point.incomeMinor)", source)
        self.assertIn("('expense', point.expenseMinor)", source)
        self.assertIn("DateFormat('yyyy-MM').format(point.month)", source)

    def test_report_csv_includes_budget_limit_spend_and_remaining(self):
        source = (ROOT / "lib/features/finance/presentation/reports_screen.dart").read_text()
        self.assertIn("'budget_actual'", source)
        self.assertIn("('budget_limit', budget.limitMinor)", source)
        self.assertIn("('budget_spent', budget.spentMinor)", source)
        self.assertIn("('budget_remaining', budget.remainingMinor)", source)
        self.assertIn("_csvTextCell(budget.name)", source)

    def test_budget_screens_show_approaching_and_over_budget_states(self):
        for name in ["reports_screen.dart", "budgets_screen.dart"]:
            source = (ROOT / "lib/features/finance/presentation" / name).read_text()
            with self.subTest(screen=name):
                self.assertIn("'Approaching budget (80%+)'", source)
                self.assertIn("'Over budget'", source)
                self.assertIn("'Within budget'", source)
                self.assertIn("limitMinor ~/ 5", source) if name == "reports_screen.dart" else self.assertIn("limit ~/ 5", source)

    def test_budget_status_copy_is_localized_in_gujarati_and_hindi(self):
        source = (ROOT / "lib/core/localization/app_strings.dart").read_text()
        for key in ["Over budget", "Approaching budget (80%+)", "Within budget"]:
            with self.subTest(key=key):
                self.assertGreaterEqual(source.count(repr(key) + ":"), 2)


if __name__ == "__main__":
    unittest.main()
