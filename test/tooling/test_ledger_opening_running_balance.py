from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
REPO = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"


class LedgerOpeningAndRunningBalanceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.repo = REPO.read_text(encoding="utf-8")
        cls.screen = SCREEN.read_text(encoding="utf-8")

    def test_opening_balance_is_calculated_before_selected_start_date(self):
        method = self.repo.split("Future<List<Map<String, Object?>>> partyOpeningBalances(", 1)[1]
        method = method.split("Future<List<Map<String, Object?>>> partySummaries()", 1)[0]
        self.assertIn("if (fromDate == null) return const []", method)
        self.assertIn("e2.entry_date < ?", method)
        self.assertIn("s.occurred_at < ?", method)
        self.assertIn("SUM(e2.amount_minor)", method)
        self.assertIn("SUM(s.amount_minor)", method)
        self.assertIn("AS opening_minor", method)

    def test_opening_balance_is_separated_by_currency_and_direction(self):
        method = self.repo.split("Future<List<Map<String, Object?>>> partyOpeningBalances(", 1)[1]
        method = method.split("Future<List<Map<String, Object?>>> partySummaries()", 1)[0]
        self.assertIn("GROUP BY e.currency_code, e.direction", method)
        self.assertIn("e2.currency_code = e.currency_code", method)
        self.assertIn("e2.direction = e.direction", method)
        self.assertIn("e3.currency_code = e.currency_code", method)
        self.assertIn("e3.direction = e.direction", method)

    def test_running_balance_adds_entries_and_subtracts_settlements(self):
        method = self.screen.split("List<Map<String, Object?>> _applyRunningBalances(", 1)[1]
        method = method.split("Future<void> _showStatement(", 1)[0]
        self.assertIn("opening['opening_minor']", method)
        self.assertIn("row['activity_type'] == 'entry' ? amount : -amount", method)
        self.assertIn("'running_balance_minor': next", method)
        self.assertIn("currency_code", method)
        self.assertIn("direction", method)

    def test_statement_loads_opening_balance_and_activity_for_same_party(self):
        method = self.screen.split("Future<void> _showStatement(", 1)[1]
        method = method.split("void _message(", 1)[0]
        self.assertIn("_repo!.partyOpeningBalances(", method)
        self.assertIn("_repo!.partyStatement(", method)
        self.assertIn("rows = _applyRunningBalances(activity, opening)", method)
        self.assertIn("Opening balance", method)
        self.assertIn("_currencyMoney(row['currency_code'] as String", method)

    def test_csv_exports_running_balance_minor_and_display_amount(self):
        method = self.screen.split("String _statementCsv(", 1)[1]
        method = method.split("Future<void> _exportStatementCsv(", 1)[0]
        self.assertIn("running_balance_minor", method)
        self.assertIn("running_balance", method)
        self.assertIn("row['running_balance_minor']", method)

    def test_pdf_statement_contains_running_balance_column(self):
        method = self.screen.split("Future<Uint8List> _buildStatementPdf(", 1)[1]
        method = method.split("Future<void> _exportStatementPdf(", 1)[0]
        self.assertIn("બાકી / Balance", method)
        self.assertIn("row['running_balance_minor']", method)
        self.assertIn("const columnWidths = <double>[60, 110, 72, 85, 90, 119]", method)


if __name__ == "__main__":
    unittest.main()
