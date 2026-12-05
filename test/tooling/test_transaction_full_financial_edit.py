from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
REPO = ROOT / "lib/features/finance/data/finance_repositories.dart"
SCREEN = ROOT / "lib/features/finance/presentation/transaction_history_screen.dart"


class TransactionFullFinancialEditTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.repository = REPO.read_text(encoding="utf-8")
        cls.screen = SCREEN.read_text(encoding="utf-8")
        cls.method = cls.repository.split(
            "Future<void> updateFinancialDetails(", 1
        )[1].split("/// Updates editable transaction fields", 1)[0]
        cls.editor = cls.screen.split(
            "Future<void> _edit(Map<String, Object?> row)", 1
        )[1].split("Future<void> _delete(", 1)[0]

    def test_repository_updates_amount_date_note_and_all_financial_links(self):
        for field in (
            "'amount_minor': amountMinor",
            "'occurred_at': occurredAt",
            "'note': note",
            "'account_id': accountId",
            "'destination_account_id': destinationAccountId",
            "'category_id': categoryId",
        ):
            self.assertIn(field, self.method)

    def test_all_changes_and_audit_event_are_atomic(self):
        self.assertIn("database.transaction((txn) async", self.method)
        self.assertIn("txn.update(", self.method)
        self.assertIn("txn.insert('audit_events'", self.method)
        self.assertIn("'action': 'financial_details_updated'", self.method)

    def test_source_account_must_be_active_and_currency_compatible(self):
        self.assertIn("Select an active source account with matching currency.", self.method)
        self.assertIn("sourceRows.first['is_archived'] == 1", self.method)
        self.assertIn("sourceRows.first['currency_code'] != currency", self.method)

    def test_transfer_requires_distinct_active_same_currency_accounts(self):
        self.assertIn("Transfer requires two different accounts and no category.", self.method)
        self.assertIn("Select an active destination account with matching currency.", self.method)
        self.assertIn("destinationAccountId == accountId", self.method)

    def test_income_expense_category_must_match_kind_and_be_active(self):
        self.assertIn("Select an active category matching the transaction type.", self.method)
        self.assertIn("categoryRows.first['kind'] != kind", self.method)
        self.assertIn("categoryRows.first['is_archived'] == 1", self.method)

    def test_ui_allows_account_and_category_edits(self):
        self.assertIn("labelText: context.tr('Account')", self.editor)
        self.assertIn("labelText: context.tr('Category')", self.editor)
        self.assertIn("labelText: 'Transfer to'", self.editor)
        self.assertIn("updateFinancialDetails(", self.editor)

    def test_ui_keeps_transaction_kind_fixed_and_uses_matching_currency(self):
        self.assertIn("Transaction type stays ${kind.toUpperCase()}", self.editor)
        self.assertIn("a['currency_code'] == currency && a['is_archived'] != 1", self.editor)
        self.assertIn("kind == 'transfer' ? null : categoryId", self.editor)


if __name__ == "__main__":
    unittest.main()
