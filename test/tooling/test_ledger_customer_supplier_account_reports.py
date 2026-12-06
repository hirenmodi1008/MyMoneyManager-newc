from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"


class LedgerCustomerSupplierAccountReportsTests(unittest.TestCase):
    def test_account_report_groups_active_settlements_by_account_currency_and_side(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<List<Map<String, Object?>>> accountSettlementSummaries")
        end = source.index("Future<List<Map<String, Object?>>> partySummaries", start)
        method = source[start:end]
        self.assertIn("s.is_reversed = 0", method)
        self.assertIn("GROUP BY s.account_id, a.name, a.is_archived", method)
        self.assertIn("e.currency_code, e.direction", method)
        self.assertIn("SUM(s.amount_minor)", method)
        self.assertIn("COUNT(s.id)", method)

    def test_party_outstanding_report_keeps_currency_groups_separate(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<List<Map<String, Object?>>> partySummaries")
        end = source.index("Future<List<Map<String, Object?>>> entries", start)
        method = source[start:end]
        self.assertIn("e.currency_code", method)
        self.assertIn("GROUP BY p.id, p.name, e.currency_code", method)
        self.assertIn("receivable_outstanding_minor", method)
        self.assertIn("payable_outstanding_minor", method)

    def test_report_ui_displays_both_report_dimensions_and_csv_export(self):
        source = SCREEN.read_text()
        self.assertIn("Customer / Supplier & Account Reports", source)
        self.assertIn("Outstanding by party and currency", source)
        self.assertIn("Settlements by account and currency", source)
        self.assertIn("_currencyMoney", source)
        self.assertIn("ledger_customer_supplier_account_report.csv", source)
        self.assertIn("0xEF, 0xBB, 0xBF", source)
        self.assertIn("RegExp(r'^[=+\\-@\\t\\r]')", source)
        self.assertIn("_showLedgerReports", source)


if __name__ == "__main__":
    unittest.main()
