from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class TransactionCategoryLedgerLocalizationTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text(encoding='utf-8')

    def test_transaction_entry_uses_locale_catalogue_for_financial_fields(self):
        source = self.read('lib/features/finance/presentation/transaction_entry_screen.dart')
        for key in ('Add transaction', 'Amount', 'From account', 'To account', 'Category', 'Date', 'Time', 'Save transaction'):
            self.assertIn(f"tr('{key}')", source)
        self.assertIn("'Transfers are account-to-account movements, not income or expense.'", source)

    def test_transaction_history_localizes_filters_and_details(self):
        source = self.read('lib/features/finance/presentation/transaction_history_screen.dart')
        for key in ('Transaction details', 'Advanced filters', 'All accounts', 'All categories', 'From date', 'To date', 'Load older transactions'):
            self.assertIn(f"tr('{key}')", source)

    def test_categories_localizes_create_rename_archive_and_main_screen(self):
        source = self.read('lib/features/finance/presentation/categories_screen.dart')
        for key in ('Add category', 'Rename category', 'Archive category?', 'Categories'):
            self.assertIn(f"tr('{key}')", source)
        self.assertIn("ctx.tr(isSub ? 'Add subcategory' : 'Add category')", source)

    def test_ledger_localizes_primary_summary_and_settlement_actions(self):
        source = self.read('lib/features/finance/presentation/ledger_screen.dart')
        for key in ('Person & Company Ledger', 'Party-wise summary', 'Ledger entries', 'Settle', 'No settlement history yet'):
            self.assertIn(f"tr('{key}')", source)
        self.assertNotIn('const Text(context.tr(', source)

    def test_dynamic_translation_keys_are_escaped_as_catalogue_literals(self):
        source = self.read('lib/core/localization/app_strings.dart')
        self.assertIn(r"'Select \$label'", source)
        self.assertIn(r"'Add \$_kind category'", source)

    def test_gujarati_and_hindi_have_transaction_and_ledger_labels(self):
        source = self.read('lib/core/localization/app_strings.dart')
        for token in ('ટ્રાન્ઝેક્શન ઉમેરો', 'રકમ', 'ટ્રાન્ઝેક્શન ઇતિહાસ', 'લેજર એન્ટ્રીઓ', 'लेनदेन जोड़ें', 'राशि', 'लेनदेन इतिहास', 'लेजर एंट्री'):
            self.assertIn(token, source)


if __name__ == '__main__':
    unittest.main()
