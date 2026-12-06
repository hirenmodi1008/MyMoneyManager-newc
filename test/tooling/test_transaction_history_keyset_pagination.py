import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class TransactionHistoryPaginationTests(unittest.TestCase):
    def test_repository_uses_descending_keyset_cursor(self):
        source = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        self.assertIn("Future<List<Map<String, Object?>>> listPage(", source)
        self.assertIn("occurred_at < ?", source)
        self.assertIn("created_at < ?", source)
        self.assertIn("id < ?", source)
        self.assertIn("ORDER BY occurred_at DESC, created_at DESC, id DESC", source)
        self.assertIn("pageSize.clamp(1, 500)", source)

    def test_cursor_must_be_complete(self):
        source = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        self.assertIn("A complete transaction page cursor is required.", source)

    def test_history_screen_appends_pages_without_fixed_5000_cap(self):
        source = (ROOT / "lib/features/finance/presentation/transaction_history_screen.dart").read_text()
        self.assertIn("_historyPageSize = 200", source)
        self.assertIn("Future<void> _loadOlder()", source)
        self.assertIn("_rows.addAll(page)", source)
        self.assertIn("Load older transactions", source)
        self.assertNotIn("_historyLoadLimit", source)

    def test_filters_remain_applied_to_all_loaded_rows(self):
        source = (ROOT / "lib/features/finance/presentation/transaction_history_screen.dart").read_text()
        self.assertIn("List<Map<String, Object?>> get _visible", source)
        self.assertIn("List<Map<String, Object?>> get _visible => _rows", source)
        repository = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        self.assertIn("Future<List<Map<String, Object?>>> searchPage(", repository)


if __name__ == "__main__":
    unittest.main()
