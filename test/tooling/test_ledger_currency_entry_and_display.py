from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"


class LedgerCurrencyEntryAndDisplayTests(unittest.TestCase):
    def test_repository_rejects_invalid_currency_code_and_amount(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<void> addEntry")
        end = source.index("Future<void> settle", start)
        method = source[start:end]
        self.assertIn("amountMinor <= 0", method)
        self.assertIn("RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)", method)
        self.assertIn("'currency_code': currencyCode", method)
        self.assertIn("'currency_code': currencyCode", method)

    def test_entry_form_uses_available_account_currencies(self):
        source = SCREEN.read_text()
        start = source.index("Future<void> _addEntry()")
        end = source.index("Future<void> _settle", start)
        method = source[start:end]
        self.assertIn("account['is_archived'] != 1", method)
        self.assertIn("account['currency_code'] as String", method)
        self.assertIn("DropdownButtonFormField<String>", method)
        self.assertIn("currencyCode: currency", method)
        self.assertNotIn("currencyCode: 'INR'", method)
        self.assertIn("Amount ($currency)", method)

    def test_ledger_summaries_keep_currency_buckets_separate(self):
        source = SCREEN.read_text()
        self.assertIn("final totals = <String, Map<String, int>>{}", source)
        self.assertIn("totals.putIfAbsent(currency", source)
        self.assertIn("_currencyMoney(total.key", source)
        self.assertIn("summary['currency_code'] as String", source)

    def test_statement_and_settlement_amounts_show_currency_code(self):
        source = SCREEN.read_text()
        self.assertIn("_currencyMoney(row['currency_code'] as String", source)
        self.assertIn("_currencyMoney(item['currency_code'] as String?", source)
        self.assertIn("_currencyMoney(currency, total - settled)", source)


if __name__ == "__main__":
    unittest.main()
