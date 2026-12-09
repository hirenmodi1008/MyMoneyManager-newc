import re
import sqlite3
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCHEMA = ROOT / "lib/core/database/finance_schema.dart"
REPOSITORY = ROOT / "lib/features/finance/data/recurring_repository.dart"
SETTINGS = ROOT / "lib/features/finance/presentation/notification_settings_screen.dart"
APP = ROOT / "lib/app/app.dart"
DART_MIGRATION_TEST = ROOT / "test/core/database/finance_schema_migration_test.dart"
STRINGS = ROOT / "lib/core/localization/app_strings.dart"


class ConfigurableBudgetThresholdTests(unittest.TestCase):
    def test_current_schema_v19_retains_defaulted_profile_preferences(self):
        source = SCHEMA.read_text()
        self.assertIn("static const version = 19;", source)
        self.assertIn("budget_warning_percent INTEGER NOT NULL DEFAULT 80", source)
        self.assertIn("budget_limit_percent INTEGER NOT NULL DEFAULT 100", source)
        self.assertIn("if (oldVersion < 17 && newVersion >= 17)", source)
        self.assertIn("'budget_warning_percent': 80", source)
        self.assertIn("'budget_limit_percent': 100", source)

    def test_both_fresh_and_migration_column_definitions_accept_valid_values(self):
        source = SCHEMA.read_text()
        warning_defs = re.findall(
            r"budget_warning_percent INTEGER NOT NULL DEFAULT 80 CHECK\(([^)]*)\)",
            source,
        )
        limit_defs = re.findall(
            r"budget_limit_percent INTEGER NOT NULL DEFAULT 100 CHECK\(([^)]*)\)",
            source,
        )
        self.assertEqual(len(warning_defs), 2)
        self.assertEqual(len(limit_defs), 2)
        for warning_check, limit_check in zip(warning_defs, limit_defs):
            db = sqlite3.connect(":memory:")
            self.addCleanup(db.close)
            db.execute("CREATE TABLE preferences(id INTEGER PRIMARY KEY)")
            db.execute(
                "ALTER TABLE preferences ADD COLUMN budget_warning_percent "
                "INTEGER NOT NULL DEFAULT 80 CHECK(" + warning_check + ")"
            )
            db.execute(
                "ALTER TABLE preferences ADD COLUMN budget_limit_percent "
                "INTEGER NOT NULL DEFAULT 100 CHECK(" + limit_check + ")"
            )
            db.execute("INSERT INTO preferences(id) VALUES (1)")
            self.assertEqual(
                db.execute(
                    "SELECT budget_warning_percent,budget_limit_percent FROM preferences"
                ).fetchone(),
                (80, 100),
            )
            db.execute(
                "UPDATE preferences SET budget_warning_percent=70,budget_limit_percent=90"
            )
            with self.assertRaises(sqlite3.IntegrityError):
                db.execute("UPDATE preferences SET budget_warning_percent=100")
            with self.assertRaises(sqlite3.IntegrityError):
                db.execute("UPDATE preferences SET budget_limit_percent=101")

    def test_repository_rejects_invalid_or_unordered_thresholds(self):
        source = REPOSITORY.read_text()
        self.assertIn("budgetWarningPercent >= budgetLimitPercent", source)
        self.assertIn("budgetWarningPercent < 1", source)
        self.assertIn("budgetLimitPercent > 100", source)
        self.assertIn("'budget_warning_percent': budgetWarningPercent", source)
        self.assertIn("'budget_limit_percent': budgetLimitPercent", source)

    def test_settings_load_save_and_display_profile_thresholds(self):
        source = SETTINGS.read_text()
        self.assertIn("row['budget_warning_percent']", source)
        self.assertIn("row['budget_limit_percent']", source)
        self.assertIn("budgetWarningPercent: _budgetWarningPercent", source)
        self.assertIn("budgetLimitPercent: _budgetLimitPercent", source)
        self.assertIn("Warning alert at", source)
        self.assertIn("Limit alert at", source)

    def test_threshold_options_always_keep_warning_below_limit(self):
        source = SETTINGS.read_text()
        self.assertIn("value < _budgetLimitPercent", source)
        self.assertIn("value > _budgetWarningPercent", source)

    def test_budget_alert_calculation_uses_saved_profile_thresholds(self):
        source = APP.read_text()
        self.assertIn("notificationPreferences['budget_warning_percent']", source)
        self.assertIn("notificationPreferences['budget_limit_percent']", source)
        self.assertIn("BigInt.from(limit) * BigInt.from(warningThreshold)", source)
        self.assertIn("BigInt.from(limit) * BigInt.from(limitThreshold)", source)

    def test_old_queued_thresholds_are_removed_when_settings_change(self):
        source = APP.read_text()
        self.assertIn("state.threshold_percent IN (?, ?)", source)
        self.assertIn("[nowIso, nowIso, warningThreshold, limitThreshold]", source)

    def test_exact_integer_threshold_boundaries(self):
        def reached(spent, limit, warning, upper):
            return [
                threshold for threshold in (warning, upper)
                if spent * 100 >= limit * threshold
            ]

        self.assertEqual(reached(6999, 10000, 70, 90), [])
        self.assertEqual(reached(7000, 10000, 70, 90), [70])
        self.assertEqual(reached(8999, 10000, 70, 90), [70])
        self.assertEqual(reached(9000, 10000, 70, 90), [70, 90])
        self.assertEqual(reached(10000, 10000, 70, 100), [70, 100])

    def test_threshold_settings_have_gujarati_and_hindi_labels(self):
        source = STRINGS.read_text()
        gu = source.split("'gu': {", 1)[1].split("'hi': {", 1)[0]
        hi = source.split("'hi': {", 1)[1]
        for label in [
            "Budget threshold alerts",
            "Warning alert at",
            "Limit alert at",
        ]:
            self.assertIn(label, gu)
            self.assertIn(label, hi)

    def test_dart_migration_test_covers_v16_to_v17(self):
        source = DART_MIGRATION_TEST.read_text()
        self.assertIn("upgrade from v16 adds configurable budget thresholds", source)
        self.assertIn("FinanceSchema.migrate(database, 16, 17)", source)


if __name__ == "__main__":
    unittest.main()
