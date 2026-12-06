from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"
HISTORY = ROOT / "lib/features/finance/presentation/transaction_history_screen.dart"
STRINGS = ROOT / "lib/core/localization/app_strings.dart"


class TransactionHistoryCategoryExportDuplicateTests(unittest.TestCase):
    def test_bulk_category_update_is_atomic_and_validates_kind(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<int> updateCategoryMany")
        end = source.index("Future<void> duplicate", start)
        method = source[start:end]
        self.assertIn("database.transaction", method)
        self.assertIn("assertProfileOwnership(requested: profileId, handle: txn)", method)
        self.assertIn("is_archived", method)
        self.assertIn("categoryKind == 'transfer'", method)
        self.assertIn("rows.first['kind'] != categoryKind", method)
        self.assertIn("_ensureNotLedgerSettlementLinked(txn, id)", method)
        self.assertIn("bulk_history_action", method)
        self.assertIn("uniqueIds.length > 500", method)

    def test_duplicate_preserves_financial_fields_but_not_bank_reference(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<void> duplicate")
        end = source.index("Future<int> softDeleteMany", start)
        method = source[start:end]
        for field in ("kind", "amount_minor", "currency_code", "occurred_at",
                      "account_id", "category_id", "destination_account_id",
                      "counterparty_name"):
            self.assertIn(field, method)
        self.assertIn("referenceCode: null", method)
        self.assertIn("_ensureNotLedgerSettlementLinked(txn, originalId)", method)
        self.assertIn("source_transaction_id", method)
        self.assertIn("_insertValidated(txn, copy", method)

    def test_history_bulk_category_and_export_are_selected_only(self):
        source = HISTORY.read_text()
        self.assertIn("_selectedIds.contains(row['id'] as String)", source)
        self.assertIn("updateCategoryMany(", source)
        self.assertIn("softDeleteMany(_selectedIds.toList())", source)
        self.assertIn("Export selected transactions", source)
        self.assertIn("bytes: Uint8List.fromList(utf8.encode(csv))", source)
        self.assertIn("allowedExtensions: ['csv']", source)
        self.assertIn("_csvCell", source)
        self.assertIn("row['currency_code']", source)
        self.assertIn("row['occurred_at']", source)

    def test_duplicate_action_is_confirmation_gated(self):
        source = HISTORY.read_text()
        self.assertIn("Duplicate transaction?", source)
        self.assertIn("if (confirmed != true || !mounted) return", source)
        self.assertIn(".duplicate(", source)
        self.assertIn("Random.secure()", source)

    def test_new_labels_have_gujarati_and_hindi_translations(self):
        source = STRINGS.read_text()
        for key in ("'Assign category to selected'", "'Export selected CSV'",
                    "'Duplicate transaction?'", "'Transaction duplicated. Review the new entry.'"):
            self.assertGreaterEqual(source.count(key), 2)


if __name__ == "__main__":
    unittest.main()
