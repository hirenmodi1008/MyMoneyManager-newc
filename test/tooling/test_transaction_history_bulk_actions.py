from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"
HISTORY = ROOT / "lib/features/finance/presentation/transaction_history_screen.dart"
STRINGS = ROOT / "lib/core/localization/app_strings.dart"


class TransactionHistoryBulkActionTests(unittest.TestCase):
    def test_bulk_soft_delete_is_atomic_and_profile_scoped(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<int> softDeleteMany")
        end = source.index("Future<void> softDelete(String id)", start)
        method = source[start:end]
        self.assertIn("ensureOwner()", method)
        self.assertIn("database.transaction", method)
        self.assertIn("assertProfileOwnership(requested: profileId, handle: txn)", method)
        self.assertIn("_ensureNotLedgerSettlementLinked(txn, id)", method)
        self.assertIn("throw StateError('A selected transaction no longer exists.')", method)
        self.assertIn("bulk_history_action", method)
        self.assertIn("uniqueIds.length > 500", method)

    def test_history_has_multi_select_and_bulk_bin_confirmation(self):
        source = HISTORY.read_text()
        self.assertIn("final Set<String> _selectedIds", source)
        self.assertIn("onLongPress: () => _toggleSelected(r)", source)
        self.assertIn("_selectVisible()", source)
        self.assertIn("_bulkMoveToBin()", source)
        self.assertIn("softDeleteMany(_selectedIds.toList())", source)
        self.assertIn("none of the selected items will be moved", source)
        load_start = source.index("Future<void> _load()")
        load_end = source.index("String? _localDateStartUtc", load_start)
        self.assertIn("_selectedIds.clear()", source[load_start:load_end])

    def test_filter_changes_clear_selection_and_keep_pagination(self):
        source = HISTORY.read_text()
        reload_start = source.index("Future<void> _reloadForFilters()")
        reload_end = source.index("Future<void> _loadOlder()", reload_start)
        method = source[reload_start:reload_end]
        self.assertIn("_selectedIds.clear()", method)
        self.assertIn("_hasOlder = page.length == _historyPageSize", method)

    def test_bulk_action_labels_have_gujarati_and_hindi_translations(self):
        source = STRINGS.read_text()
        for key in ("'Move selected transactions to Bin?'", "'Select all visible'",
                    "'Move selected to Bin'", "'Clear selection'"):
            self.assertGreaterEqual(source.count(key), 2)


if __name__ == "__main__":
    unittest.main()
