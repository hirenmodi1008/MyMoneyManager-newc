from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/finance/presentation/accounts_screen.dart"
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"
DART_TEST = ROOT / "test/features/finance/presentation/account_transfer_history_direction_test.dart"
LOCALIZATION = ROOT / "lib/core/localization/app_strings.dart"
DASHBOARD = ROOT / "lib/features/dashboard/presentation/dashboard_screen.dart"
DASHBOARD_TEST = ROOT / "test/features/dashboard/dashboard_transfer_account_context_test.dart"


class AccountTransferHistoryTests(unittest.TestCase):
    def test_history_classifies_transfer_by_selected_account_role(self):
        source = SCREEN.read_text()
        self.assertIn("r['destination_account_id'] == currentAccountId", source)
        self.assertIn("r['account_id'] == currentAccountId", source)
        self.assertIn("context.tr('Transfer in')", source)
        self.assertIn("context.tr('Transfer out')", source)

    def test_history_shows_counterparty_and_balance_direction_sign(self):
        source = SCREEN.read_text()
        self.assertIn("otherAccountName", source)
        self.assertIn("kind == 'income' || isTransferIn", source)
        self.assertIn("kind == 'expense' || isTransferOut", source)
        self.assertIn("context.tr('From')", source)
        self.assertIn("context.tr('To')", source)

    def test_history_respects_user_date_format_and_localized_labels(self):
        source = SCREEN.read_text()
        self.assertIn("DateFormatPreferences.load()", source)
        self.assertIn("DateFormatPreferences.format(date, datePattern)", source)
        strings = LOCALIZATION.read_text()
        self.assertIn("'From': 'તરફથી'", strings)
        self.assertIn("'To': 'તરફ'", strings)
        self.assertIn("'From': 'से'", strings)
        self.assertIn("'To': 'को'", strings)

    def test_account_balance_keeps_transfer_in_and_out_separate(self):
        source = REPOSITORY.read_text()
        self.assertIn("transferInMinor -", source)
        self.assertIn("transferOutMinor;", source)
        self.assertIn("t.kind = 'transfer' AND t.destination_account_id = a.id", source)
        self.assertIn("t.kind = 'transfer' AND t.account_id = a.id", source)

    def test_dashboard_recent_transfer_shows_both_accounts(self):
        source = DASHBOARD.read_text()
        self.assertIn("destinationAccount: _accountNames[row['destination_account_id']]", source)
        self.assertIn("kind == 'transfer' && destinationAccount.isNotEmpty", source)
        self.assertIn("$account → $destinationAccount", source)
        self.assertIn("source and destination accounts", DASHBOARD_TEST.read_text().lower())

    def test_dart_regression_test_covers_both_transfer_directions(self):
        source = DART_TEST.read_text()
        self.assertIn("Transfer in", source)
        self.assertIn("Transfer out", source)
        self.assertIn("correct balance direction sign", source)


if __name__ == "__main__":
    unittest.main()
