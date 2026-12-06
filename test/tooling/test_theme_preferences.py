from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]

class ThemePreferenceTests(unittest.TestCase):
    def read(self, path):
        return (ROOT / path).read_text()

    def test_theme_preference_is_device_scoped_persisted_and_validated(self):
        source = self.read('lib/core/preferences/app_theme_preferences.dart')
        self.assertIn('FlutterSecureStorage', source)
        self.assertIn("'app_theme_mode'", source)
        self.assertIn("['system', 'light', 'dark']", source)
        self.assertIn('supportedModes.contains(value)', source)
        self.assertIn('themeModeNotifier.value = _parse(value)', source)

    def test_app_reacts_to_theme_preference_and_retains_system_default(self):
        source = self.read('lib/app/app.dart')
        self.assertIn('AppThemePreferences.load()', source)
        self.assertIn('ValueListenableBuilder<ThemeMode>', source)
        self.assertIn('themeMode: themeMode', source)
        self.assertIn('themeModeNotifier', source)

    def test_settings_exposes_all_modes_and_persists_selection(self):
        source = self.read('lib/features/settings/presentation/settings_screen.dart')
        self.assertIn("value: 'system'", source)
        self.assertIn("value: 'light'", source)
        self.assertIn("value: 'dark'", source)
        self.assertIn('AppThemePreferences.save(value)', source)

    def test_bank_sms_can_be_pasted_without_inbox_permission_and_requires_review(self):
        source = self.read('lib/features/finance/presentation/bank_sms_import_screen.dart')
        self.assertIn('Clipboard.getData(Clipboard.kTextPlain)', source)
        self.assertIn("'Paste from clipboard'", source)
        self.assertIn('_parseBatch', source)
        self.assertIn('No transaction has been saved yet. Review transaction details before saving.', source)
        manifest = self.read('android/app/src/main/AndroidManifest.xml')
        self.assertNotIn('android.permission.READ_SMS', manifest)
        self.assertNotIn('android.permission.RECEIVE_SMS', manifest)

if __name__ == '__main__':
    unittest.main()
