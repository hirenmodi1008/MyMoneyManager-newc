from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class AppLocalizationFoundationTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text(encoding='utf-8')

    def test_three_supported_locales_and_flutter_delegates_are_registered(self):
        source = self.read('lib/app/app.dart')
        for token in (
            "Locale('en')", "Locale('gu')", "Locale('hi')",
            'GlobalMaterialLocalizations.delegate',
            'GlobalWidgetsLocalizations.delegate',
            'GlobalCupertinoLocalizations.delegate',
            'locale: locale',
        ):
            self.assertIn(token, source)

    def test_language_preference_is_device_level_and_validated(self):
        source = self.read('lib/core/preferences/app_language_preferences.dart')
        self.assertIn("storageKey = 'app_language_code'", source)
        self.assertIn("['en', 'gu', 'hi']", source)
        self.assertIn('ValueNotifier<Locale>', source)
        self.assertIn('Unsupported language', source)

    def test_settings_exposes_persisted_language_selector(self):
        source = self.read('lib/features/settings/presentation/settings_screen.dart')
        self.assertIn("_selectLanguage", source)
        self.assertIn("Choose app language", source)
        self.assertIn('AppLanguagePreferences.save(value)', source)

    def test_dashboard_uses_translation_catalogue_for_primary_navigation_and_totals(self):
        source = self.read('lib/features/dashboard/presentation/dashboard_screen.dart')
        for token in (
            "tr('Income')", "tr('Expense')", "tr('Transfer')",
            "tr('Accounts')", "tr('Categories')", "tr('Notifications')",
            "tr('Ledger')", "tr('Recent transactions')",
        ):
            self.assertIn(token, source)

    def test_catalogue_has_gujarati_and_hindi_core_finance_terms(self):
        source = self.read('lib/core/localization/app_strings.dart')
        for token in ("'gu':", "'hi':", "'આવક'", "'खर्च'", "'લેજર'", "'लेजर'"):
            self.assertIn(token, source)


if __name__ == '__main__':
    unittest.main()
