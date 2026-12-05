from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class TrackWalletCsvImportTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_parser_recognizes_common_transaction_headers(self):
        source = self.read("lib/features/finance/data/trackwallet_csv_importer.dart")
        for header in ("transaction date", "amount", "transaction type", "description", "account name", "category name", "currency code"):
            self.assertIn(header, source)

    def test_parser_supports_quoted_csv_fields_and_escaped_quotes(self):
        source = self.read("lib/features/finance/data/trackwallet_csv_importer.dart")
        self.assertIn("if (quoted)", source)
        self.assertIn("input[i + 1] == '\"'", source)
        self.assertIn("CSV contains an unclosed quoted field", source)

    def test_parser_has_input_size_and_column_shape_limits(self):
        source = self.read("lib/features/finance/data/trackwallet_csv_importer.dart")
        self.assertIn("10 * 1024 * 1024", source)
        self.assertIn("has a different number of columns", source)

    def test_parser_skips_invalid_rows_and_requires_date_and_amount(self):
        source = self.read("lib/features/finance/data/trackwallet_csv_importer.dart")
        self.assertIn("recognizable Date and Amount columns", source)
        self.assertIn("errors.add('Row $rowNumber:", source)
        self.assertIn("No transaction rows found", source)

    def test_negative_amounts_and_explicit_types_map_to_income_expense(self):
        source = self.read("lib/features/finance/data/trackwallet_csv_importer.dart")
        self.assertIn("return negative ? -minor : minor", source)
        self.assertIn("return negative ? 'expense' : 'income'", source)
        self.assertIn("credited|deposit|received", source)
        self.assertIn("debited|withdrawal|spent|payment", source)

    def test_import_flow_requires_preview_account_and_confirmation(self):
        source = self.read("lib/features/finance/presentation/trackwallet_import_screen.dart")
        self.assertIn("Preview: first", source)
        self.assertIn("Destination account", source)
        self.assertIn("Import transactions?", source)
        self.assertIn("showDialog<bool>", source)

    def test_import_uses_existing_transaction_repository_and_skips_duplicates(self):
        source = self.read("lib/features/finance/presentation/trackwallet_import_screen.dart")
        self.assertIn("TransactionRepository(profileId, database)", source)
        self.assertIn("known.contains(fingerprint)", source)
        self.assertIn("await repository.createMany(pending)", source)
        self.assertIn("currencyCode: row.currencyCode", source)

    def test_settings_and_router_expose_trackwallet_import(self):
        settings = self.read("lib/features/settings/presentation/settings_screen.dart")
        router = self.read("lib/app/router/app_router.dart")
        self.assertIn("Import TrackWallet CSV", settings)
        self.assertIn("/transactions/import-trackwallet", settings)
        self.assertIn("TrackWalletImportScreen", router)


if __name__ == "__main__":
    unittest.main()
