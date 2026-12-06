from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
REPO = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"


class LedgerPartyProfileManagementTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.repo = REPO.read_text(encoding="utf-8")
        cls.screen = SCREEN.read_text(encoding="utf-8")

    def test_party_update_validates_name_type_and_active_party(self):
        method = self.repo.split("Future<void> updateParty(", 1)[1]
        method = method.split("Future<void> archiveParty(", 1)[0]
        self.assertIn("name.trim()", method)
        self.assertIn("!{'person', 'company'}.contains(type)", method)
        self.assertIn("is_archived = 0", method)
        for field in ["'name': clean", "'party_type': type", "'phone': phone?.trim()", "'note': note?.trim()"]:
            self.assertIn(field, method)

    def test_archive_is_transactional_and_refuses_outstanding_balance(self):
        method = self.repo.split("Future<void> archiveParty(", 1)[1]
        method = method.split("Future<void> restoreParty(", 1)[0]
        self.assertIn("database.transaction((txn) async", method)
        self.assertIn("SUM(amount_minor - settled_minor)", method)
        self.assertIn("if (outstanding > 0)", method)
        self.assertIn("'is_archived': 1", method)
        self.assertNotIn("delete(", method.lower())

    def test_archive_preserves_financial_history_tables(self):
        method = self.repo.split("Future<void> archiveParty(", 1)[1]
        method = method.split("Future<void> restoreParty(", 1)[0]
        for table in ["ledger_entries", "ledger_settlements", "money_transactions"]:
            self.assertNotIn(f"delete('{table}'", method)
        self.assertIn("ledger_parties", method)

    def test_archived_parties_can_be_listed_and_restored(self):
        listing = self.repo.split("Future<List<Map<String, Object?>>> listArchivedParties()", 1)[1]
        listing = listing.split("Future<void> updateParty(", 1)[0]
        self.assertIn("is_archived = 1", listing)
        restore = self.repo.split("Future<void> restoreParty(", 1)[1]
        restore = restore.split("Future<void> addEntry(", 1)[0]
        self.assertIn("'is_archived': 0", restore)

    def test_ui_supports_edit_archive_confirmation_and_restore(self):
        for value in [
            "Future<void> _editParty(",
            "Future<void> _archiveParty(",
            "Archive party?",
            "Its ledger entries and settlement history will be preserved",
            "Future<void> _showArchivedParties()",
            "Archived parties",
            "Restore",
            "Edit details",
        ]:
            self.assertIn(value, self.screen)

    def test_party_action_menu_and_archived_list_are_accessible(self):
        self.assertIn("PopupMenuButton<String>", self.screen)
        self.assertIn("onPressed: _showArchivedParties", self.screen)
        self.assertIn("await _repo!.updateParty(", self.screen)
        self.assertIn("await _repo!.archiveParty(partyId)", self.screen)
        self.assertIn("await _repo!.restoreParty(", self.screen)


if __name__ == "__main__":
    unittest.main()
