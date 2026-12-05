from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]

class DateFormatPreferenceTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_supported_formats_are_exact_requested_formats(self):
        source = self.read("lib/core/preferences/date_format_preferences.dart")
        for pattern in ("dd/MM/yyyy", "MM/dd/yyyy", "yyyy-MM-dd"):
            self.assertIn(f"'{pattern}'", source)

    def test_preference_is_persisted_and_validated(self):
        source = self.read("lib/core/preferences/date_format_preferences.dart")
        self.assertIn("FlutterSecureStorage", source)
        self.assertIn("storageKey", source)
        self.assertIn("supportedPatterns.contains(pattern)", source)

    def test_settings_has_live_preview_and_persists_selection(self):
        source = self.read("lib/features/settings/presentation/settings_screen.dart")
        self.assertIn("DropdownButtonFormField<String>", source)
        self.assertIn("Live preview", source)
        self.assertIn("DateFormatPreferences.save(value)", source)

    def test_settings_route_and_dashboard_entry_are_wired(self):
        router = self.read("lib/app/router/app_router.dart")
        dashboard = self.read("lib/features/dashboard/presentation/dashboard_screen.dart")
        self.assertIn("'/settings'", router)
        self.assertIn("SettingsScreen()", router)
        self.assertIn("DateFormat(_datePattern)", dashboard)
        self.assertIn("'/settings'", dashboard)

    def test_finance_screens_apply_the_selected_date_format(self):
        paths = [
            "lib/features/finance/presentation/ledger_screen.dart",
            "lib/features/finance/presentation/reports_screen.dart",
            "lib/features/finance/presentation/transaction_history_screen.dart",
            "lib/features/finance/presentation/transaction_entry_screen.dart",
            "lib/features/finance/presentation/recurring_screen.dart",
            "lib/features/finance/presentation/notification_diagnostics_screen.dart",
        ]
        for path in paths:
            with self.subTest(path=path):
                source = self.read(path)
                self.assertIn("DateFormatPreferences", source)
                if path.endswith("reports_screen.dart"):
                    self.assertIn("DateFormat(datePattern)", source)
                else:
                    self.assertIn("DateFormat(_datePattern)", source)

if __name__ == "__main__":
    unittest.main()
