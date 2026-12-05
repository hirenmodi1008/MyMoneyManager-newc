from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"
REPO = ROOT / "lib/features/finance/data/ledger_repository.dart"


class LedgerMultiplePaymentHistoryTests(unittest.TestCase):
    def test_payment_dialog_uses_only_active_currency_compatible_accounts(self):
        source = SCREEN.read_text(encoding="utf-8")
        method = source.split("Future<void> _settle(", 1)[1]
        method = method.split("String _csvCell(", 1)[0]
        self.assertIn("a['currency_code'] == currency && a['is_archived'] != 1", method)

    def test_payment_receipt_date_can_be_selected_and_is_persisted(self):
        source = SCREEN.read_text(encoding="utf-8")
        method = source.split("Future<void> _settle(", 1)[1]
        method = method.split("String _csvCell(", 1)[0]
        self.assertIn("DateTime occurredAt = DateTime.now()", method)
        self.assertIn("Payment / receipt date", method)
        self.assertIn("showDatePicker(", method)
        self.assertIn("occurredAt: occurredAt", method)

    def test_partial_payment_and_overpayment_validation_remain_in_repository(self):
        source = REPO.read_text(encoding="utf-8")
        method = source.split("Future<void> settle(", 1)[1]
        method = method.split("Future<List<Map<String, Object?>>> settlements(", 1)[0]
        self.assertIn("amountMinor > amount - settled", method)
        self.assertIn("Settlement exceeds the outstanding amount.", method)
        self.assertIn("txn.insert('ledger_settlements'", method)
        self.assertIn("txn.update(", method)
        self.assertIn("database.transaction((txn) async", method)

    def test_history_is_newest_first_and_shows_total_and_count(self):
        source = SCREEN.read_text(encoding="utf-8")
        self.assertIn("..sort((a, b) => (b['occurred_at'] as String)", source)
        self.assertIn("final settlementTotal = activeHistory.fold<int>(", source)
        self.assertIn("Total recorded payments / receipts", source)
        self.assertIn("' • ${activeHistory.length} active payment(s)'", source)

    def test_history_keeps_individual_payment_amount_date_account_and_note(self):
        source = SCREEN.read_text(encoding="utf-8")
        self.assertIn("title: Text(\n                                        '${_currencyMoney(item['currency_code'] as String? ?? 'INR', (item['amount_minor'] as num).toInt())}'", source)
        self.assertIn("item['occurred_at']", source)
        self.assertIn("item['account_name']", source)
        self.assertIn("item['note']", source)


if __name__ == "__main__":
    unittest.main()
