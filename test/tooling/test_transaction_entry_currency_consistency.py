import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class TransactionEntryCurrencyConsistencyTests(unittest.TestCase):
    def test_full_transaction_entry_uses_selected_source_account_currency(self):
        source = (ROOT / "lib/features/finance/presentation/transaction_entry_screen.dart").read_text()
        self.assertIn("String get _selectedCurrencyCode", source)
        self.assertIn("prefixText: '$_selectedCurrencyCode '", source)
        self.assertIn("currencyCode: currencyCode", source)
        self.assertIn("final currencyCode = sourceAccount['currency_code'] as String? ?? 'INR';", source)

    def test_transfer_destination_picker_only_offers_same_currency_accounts(self):
        source = (ROOT / "lib/features/finance/presentation/transaction_entry_screen.dart").read_text()
        self.assertIn("List<Map<String, Object?>> get _eligibleDestinations", source)
        normalized = re.sub(r"\s+", "", source)
        self.assertIn("_currencyForAccount(account['id']asString?)==_selectedCurrencyCode", normalized)
        self.assertIn("_eligibleDestinations,", source)
        self.assertIn("Transfer accounts must use the same currency.", source)

    def test_quick_entry_uses_account_currency_and_filters_transfer_destination(self):
        source = (ROOT / "lib/features/finance/presentation/quick_entry_sheet.dart").read_text()
        self.assertIn("String get _selectedCurrencyCode => _currencyForAccount(_accountId);", source)
        self.assertIn("prefixText: '$_selectedCurrencyCode '", source)
        self.assertIn("rows: _eligibleDestinations", source)
        self.assertIn("currencyCode: currencyCode", source)
        self.assertIn("Transfers require accounts with the same currency.", source)

    def test_repository_is_final_guard_for_source_and_destination_currency(self):
        source = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        start = source.index("Future<void> _insertValidated(")
        end = source.index("Future<List<Map<String, Object?>>> list(", start)
        method = source[start:end]
        self.assertIn("Transaction currency must match the source account currency.", method)
        self.assertIn("Transfer accounts must use the same currency.", method)

    def test_gujarati_and_hindi_have_transfer_currency_explanations(self):
        source = (ROOT / "lib/core/localization/app_strings.dart").read_text()
        self.assertIn("'Transfer accounts must use the same currency.'", source)
        self.assertIn("'ટ્રાન્સફર માટે બંને ખાતાનું ચલણ એકસરખું હોવું જોઈએ.'", source)
        self.assertIn("'ट्रांसफर के लिए दोनों खातों की मुद्रा समान होनी चाहिए।'", source)


if __name__ == '__main__':
    unittest.main()
