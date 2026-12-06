from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
REPO = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"
SCHEMA = ROOT / "lib/core/database/finance_schema.dart"


class LedgerSettlementEditReversalTests(unittest.TestCase):
    def test_schema_migration_adds_reversal_audit_columns(self):
        source = SCHEMA.read_text(encoding="utf-8")
        self.assertIn("static const version = 18", source)
        self.assertIn("ALTER TABLE ledger_settlements ADD COLUMN is_reversed", source)
        self.assertIn("ALTER TABLE ledger_settlements ADD COLUMN reversed_at", source)
        self.assertIn("ALTER TABLE ledger_settlements ADD COLUMN reversal_note", source)

    def test_edit_updates_linked_transaction_and_ledger_event_atomically(self):
        source = REPO.read_text(encoding="utf-8")
        method = source.split("Future<void> editSettlement(", 1)[1]
        method = method.split("Future<void> reverseSettlement(", 1)[0]
        self.assertIn("database.transaction((txn) async", method)
        self.assertIn("settled - previous + amountMinor > total", method)
        self.assertIn("txn.update('money_transactions'", method)
        self.assertIn("txn.update('ledger_settlements'", method)
        self.assertIn("settled_minor", method)
        self.assertIn("'action': 'edited'", method)

    def test_edit_blocks_missing_linked_transaction_and_wrong_account(self):
        source = REPO.read_text(encoding="utf-8")
        method = source.split("Future<void> editSettlement(", 1)[1]
        method = method.split("Future<void> reverseSettlement(", 1)[0]
        self.assertIn("Linked finance transaction is missing; edit is blocked.", method)
        self.assertIn("Select an active account with matching currency.", method)

    def test_reversal_is_compensating_transaction_and_preserves_original(self):
        source = REPO.read_text(encoding="utf-8")
        method = source.split("Future<void> reverseSettlement(", 1)[1]
        method = method.split("Future<List<Map<String, Object?>>> settlements(", 1)[0]
        self.assertIn("originalKind == 'income' ? 'expense' : 'income'", method)
        self.assertIn("Linked finance transaction does not match this settlement; reversal is blocked.", method)
        self.assertIn("'id': 'txn_$reverseId'", method)
        self.assertIn("txn.insert('money_transactions'", method)
        self.assertIn("'is_reversed': 1", method)
        self.assertIn("'reversed_at': now.toIso8601String()", method)
        self.assertIn("settled_minor", method)
        self.assertIn("database.transaction((txn) async", method)

    def test_reversed_events_excluded_from_statement_and_opening_balance(self):
        source = REPO.read_text(encoding="utf-8")
        self.assertIn("'s.is_reversed = 0'", source)
        self.assertIn("WHERE s.is_reversed = 0", source)

    def test_ui_exposes_edit_and_reverse_and_marks_reversed_events(self):
        source = SCREEN.read_text(encoding="utf-8")
        self.assertIn("Future<void> _editSettlement(", source)
        self.assertIn("Future<void> _reverseSettlement(", source)
        self.assertIn("PopupMenuItem(value: 'edit'", source)
        self.assertIn("PopupMenuItem(value: 'reverse'", source)
        self.assertIn(" • REVERSED", source)


if __name__ == "__main__":
    unittest.main()
