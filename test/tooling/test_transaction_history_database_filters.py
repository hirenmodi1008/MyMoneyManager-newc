import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class TransactionHistoryDatabaseFilterTests(unittest.TestCase):
    def test_repository_filters_before_pagination(self):
        source = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        start = source.index("Future<List<Map<String, Object?>>> searchPage(")
        end = source.index("Future<List<Map<String, Object?>>> listPage(", start)
        method = source[start:end]
        for fragment in (
            "t.kind = ?", "t.account_id = ?", "t.destination_account_id = ?",
            "t.category_id = ?", "t.currency_code = ?", "t.occurred_at >= ?", "t.occurred_at < ?",
            "t.amount_minor >= ?", "t.amount_minor <= ?",
            "LOWER(COALESCE(t.note, '')) LIKE ?",
            "LEFT JOIN accounts src", "LEFT JOIN accounts dst",
            "LEFT JOIN categories cat", "LIMIT ?",
        ):
            self.assertIn(fragment, method)

    def test_keyset_cursor_applies_after_filter_predicates(self):
        source = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        start = source.index("Future<List<Map<String, Object?>>> searchPage(")
        end = source.index("Future<List<Map<String, Object?>>> listPage(", start)
        method = source[start:end]
        self.assertIn("t.occurred_at < ?", method)
        self.assertIn("t.created_at < ?", method)
        self.assertIn("t.id < ?", method)
        self.assertIn("ORDER BY t.occurred_at DESC, t.created_at DESC, t.id DESC", method)

    def test_screen_sends_filter_values_to_database_query(self):
        source = (ROOT / "lib/features/finance/presentation/transaction_history_screen.dart").read_text()
        self.assertIn("TransactionRepository(pid, db).searchPage(", source)
        for fragment in (
            "kind: _kind", "accountId: _accountFilter",
            "categoryId: _categoryFilter", "currencyCode: _currencyFilter", "fromUtc: _localDateStartUtc(_fromDate)",
            "toUtc: _localDateEndExclusiveUtc(_toDate)",
            "minAmountMinor: minMinor", "maxAmountMinor: maxMinor",
            "query: _query",
        ):
            self.assertIn(fragment, source)

    def test_filter_changes_reload_first_page_and_old_page_is_guarded(self):
        source = (ROOT / "lib/features/finance/presentation/transaction_history_screen.dart").read_text()
        self.assertIn("Future<void> _reloadForFilters()", source)
        self.assertIn("requestId != _filterRequestId", source)
        self.assertIn("_rows = page", source)


if __name__ == "__main__":
    unittest.main()


class TransactionHistoryCurrencySafetyTests(unittest.TestCase):
    def test_amount_bounds_require_a_single_currency(self):
        source = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        start = source.index("Future<List<Map<String, Object?>>> searchPage(")
        end = source.index("Future<List<Map<String, Object?>>> listPage(", start)
        method = source[start:end]
        self.assertIn("Amount bounds require one selected currency.", method)
        self.assertIn("RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)", method)

    def test_history_displays_transaction_currency_not_fixed_inr(self):
        source = (ROOT / "lib/features/finance/presentation/transaction_history_screen.dart").read_text()
        self.assertIn("_money(r['amount_minor'], r['currency_code'])", source)
        self.assertIn("_money(row['amount_minor'], row['currency_code'])", source)
        self.assertIn("NumberFormat.currency(", source)
        self.assertNotIn("return '₹$whole.$fraction';", source)

    def test_currency_filter_is_user_selectable_and_amount_inputs_are_gated(self):
        source = (ROOT / "lib/features/finance/presentation/transaction_history_screen.dart").read_text()
        self.assertIn("value: _currencyFilter", source)
        self.assertIn("enabled: _currencyFilter != 'all'", source)
        self.assertIn("_currencyFilter = 'all';", source)
        self.assertIn("Select one currency to filter by amount.", source)
