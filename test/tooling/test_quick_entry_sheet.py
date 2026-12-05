from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]

class QuickEntrySheetTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_sheet_supports_all_transaction_kinds(self):
        source = self.read("lib/features/finance/presentation/quick_entry_sheet.dart")
        for kind in ("income", "expense", "transfer"):
            self.assertIn(f"value: '{kind}'", source)

    def test_sheet_loads_profile_accounts_and_categories(self):
        source = self.read("lib/features/finance/presentation/quick_entry_sheet.dart")
        self.assertIn("AccountRepository(profileId, database).list()", source)
        self.assertIn("CategoryRepository(profileId, database).list(_kind)", source)

    def test_save_uses_existing_transaction_repository_and_domain_record(self):
        source = self.read("lib/features/finance/presentation/quick_entry_sheet.dart")
        self.assertIn("TransactionRepository(profileId, database).create(", source)
        self.assertIn("MoneyTransactionRecord(", source)
        self.assertIn("TransactionTimestamp.toUtcIso8601(_occurredAtLocal)", source)

    def test_sheet_allows_backdated_entries_without_changing_the_clock_time(self):
        source = self.read("lib/features/finance/presentation/quick_entry_sheet.dart")
        self.assertIn("Future<void> _chooseDate()", source)
        self.assertIn("showDatePicker(", source)
        self.assertIn("DateFormatPreferences.load()", source)
        self.assertIn("DateFormat(_datePattern).format(_occurredAtLocal)", source)
        self.assertIn("TransactionTimestamp.combineLocalDateAndTime(", source)
        self.assertIn("timeSource: _occurredAtLocal", source)
        self.assertIn("lastDate: DateTime(today.year, today.month, today.day)", source)
        self.assertIn("Date: ${DateFormat(_datePattern).format(_occurredAtLocal)}", source)

    def test_transfer_requires_distinct_accounts_and_matching_currency(self):
        source = self.read("lib/features/finance/presentation/quick_entry_sheet.dart")
        self.assertIn("_destinationId == _accountId", source)
        self.assertIn("Transfers require accounts with the same currency.", source)

    def test_dashboard_opens_sheet_and_refreshes_after_save(self):
        source = self.read("lib/features/dashboard/presentation/dashboard_screen.dart")
        self.assertIn("showModalBottomSheet<bool>", source)
        self.assertIn("QuickEntrySheet()", source)
        self.assertIn("if (saved == true && mounted) await _refresh()", source)

if __name__ == "__main__":
    unittest.main()
