import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class AccountCurrencyCreationAndBalanceDisplayTests(unittest.TestCase):
    def test_account_creation_accepts_and_persists_currency_code(self):
        screen = (ROOT / "lib/features/finance/presentation/accounts_screen.dart").read_text()
        repo = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        self.assertIn("TextEditingController(text: 'INR')", screen)
        self.assertIn("Currency code (3 letters)", screen)
        self.assertIn("currencyCode: currencyCode", screen)
        self.assertIn("'currency_code': account.currencyCode", repo)

    def test_account_repository_rejects_invalid_currency_and_empty_name(self):
        repo = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        start = repo.index("Future<void> create(AccountRecord account)")
        end = repo.index("String? _normalizeLast4", start)
        method = repo[start:end]
        self.assertIn("RegExp(r'^[A-Z]{3}$').hasMatch(account.currencyCode)", method)
        self.assertIn("Account name cannot be empty.", method)

    def test_currency_labels_are_localized_in_gujarati_and_hindi(self):
        source = (ROOT / "lib/core/localization/app_strings.dart").read_text()
        for fragment in (
            "'Currency code (3 letters)'", "'ચલણ કોડ (3 અક્ષર)'",
            "'मुद्रा कोड (3 अक्षर)'", "'Opening balance'",
        ):
            self.assertIn(fragment, source)

    def test_account_cards_and_history_use_their_own_currency(self):
        screen = (ROOT / "lib/features/finance/presentation/accounts_screen.dart").read_text()
        normalized = re.sub(r"\s+", " ", screen)
        self.assertIn("_money( balance?.openingBalanceMinor ?? 0, a['currency_code'] as String? ?? 'INR')", normalized)
        self.assertIn("_money( balance?.currentBalanceMinor ?? 0, a['currency_code'] as String? ?? 'INR')", normalized)
        self.assertIn("r['currency_code'] as String? ?? 'INR'", screen)
        self.assertNotIn("String _money(int minor) => '₹", screen)

    def test_both_account_creation_forms_expose_every_supported_account_type(self):
        account_screen = (ROOT / "lib/features/finance/presentation/accounts_screen.dart").read_text()
        transaction_screen = (ROOT / "lib/features/finance/presentation/transaction_entry_screen.dart").read_text()
        repository = (ROOT / "lib/features/finance/data/finance_repositories.dart").read_text()
        supported = ("bank", "cash", "savings", "credit", "other")
        for account_type in supported:
            self.assertIn(f"value: '{account_type}'", account_screen)
            self.assertIn(f"value: '{account_type}'", transaction_screen)
            self.assertIn(f"'{account_type}'", repository)


if __name__ == '__main__':
    unittest.main()
