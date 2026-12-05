from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
REPO = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCHEMA = ROOT / "lib/core/database/finance_schema.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"


class LedgerSettlementHistoryTests(unittest.TestCase):
    def test_settlement_history_is_written_in_same_database_transaction(self):
        source = REPO.read_text()
        settle = source[source.index("Future<void> settle("):source.index("Future<List<Map<String, Object?>>> settlements(")]
        self.assertIn("database.transaction((txn) async", settle)
        self.assertIn("txn.insert('ledger_settlements'", settle)
        self.assertIn("txn.update(", settle)
        self.assertLess(settle.index("txn.insert('ledger_settlements'"), settle.index("txn.update("))

    def test_settlement_history_records_amount_date_and_note(self):
        source = REPO.read_text()
        self.assertIn("'amount_minor': amountMinor", source)
        self.assertIn("'occurred_at': eventAt.toIso8601String()", source)
        self.assertIn("'note': note?.trim()", source)

    def test_history_query_is_scoped_to_profile_database_and_entry(self):
        source = REPO.read_text()
        self.assertIn("void _check() => assertProfileOwnership", source)
        self.assertIn("Future<List<Map<String, Object?>>> settlements({String? entryId})", source)
        self.assertIn("WHERE s.entry_id = ?", source)
        self.assertIn("LEFT JOIN accounts a ON a.id = s.account_id", source)

    def test_ui_loads_and_displays_settlement_history(self):
        source = SCREEN.read_text()
        self.assertIn("final settlements = await repo.settlements();", source)
        self.assertIn("_settlements = settlements", source)
        self.assertIn("No settlement history yet", source)
        self.assertIn("Icons.receipt_long_outlined", source)

    def test_schema_links_history_to_account_and_transaction(self):
        source = SCHEMA.read_text()
        self.assertIn("static const version = 18;", source)
        self.assertIn("CREATE TABLE ledger_settlements", source)
        self.assertIn("account_id TEXT", source)
        self.assertIn("transaction_id TEXT", source)
        self.assertIn("CREATE INDEX idx_ledger_settlements_entry_date", source)
        self.assertIn("oldVersion < 11 && newVersion >= 11", source)

    def test_settlement_creates_income_or_expense_transaction_atomically(self):
        source = REPO.read_text()
        settle = source[source.index("Future<void> settle("):source.index("Future<List<Map<String, Object?>>> settlements(")]
        self.assertIn("required String accountId", settle)
        self.assertIn("'kind': kind", settle)
        self.assertIn("'account_id': accountId", settle)
        self.assertIn("'transaction_id': financeTransactionId", settle)
        self.assertIn("Settlement account currency must match", settle)

    def test_ledger_screen_requires_compatible_cash_or_bank_account(self):
        source = SCREEN.read_text()
        self.assertIn("AccountRepository(pid, db).list()", source)
        self.assertIn("Cash / Bank account", source)
        self.assertIn("compatibleAccounts", source)
        self.assertIn("account_name", source)


if __name__ == "__main__":
    unittest.main()
