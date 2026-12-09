import unittest
import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCHEMA = ROOT / "lib/core/database/finance_schema.dart"
SETTINGS = ROOT / "lib/features/finance/presentation/notification_settings_screen.dart"
APP = ROOT / "lib/app/app.dart"
ROUTER = ROOT / "lib/app/router/app_router.dart"
DART_MIGRATION_TEST = ROOT / "test/core/database/finance_schema_migration_test.dart"


class FullProjectAuditTests(unittest.TestCase):
    def test_current_schema_v19_keeps_wide_thresholds_and_seeds_default_categories(self):
        source = SCHEMA.read_text()
        self.assertIn("static const version = 19;", source)
        self.assertIn("if (oldVersion < 19 && newVersion >= 19)", source)
        self.assertIn("await seedDefaultCategories(database);", source)
        fresh = source.split("CREATE TABLE budget_notification_state (", 1)[1].split("''');", 1)[0]
        self.assertIn("threshold_percent INTEGER NOT NULL CHECK(threshold_percent BETWEEN 1 AND 100)", fresh)

    def test_v18_migration_preserves_rows_and_accepts_custom_thresholds(self):
        source = SCHEMA.read_text()
        migration = source.split("if (oldVersion < 18 && newVersion >= 18)", 1)[1].split(
            "if (newVersion > oldVersion)", 1
        )[0]
        self.assertIn("CREATE TABLE budget_notification_state_v18", migration)
        self.assertIn("INSERT INTO budget_notification_state_v18", migration)
        self.assertIn("FROM budget_notification_state", migration)
        self.assertIn("DROP TABLE budget_notification_state", migration)
        self.assertIn("ALTER TABLE budget_notification_state_v18 RENAME TO budget_notification_state", migration)

        db = sqlite3.connect(":memory:")

        self.addCleanup(db.close)
        db.execute("PRAGMA foreign_keys=ON")
        db.execute("CREATE TABLE budgets(id TEXT PRIMARY KEY)")
        db.execute("INSERT INTO budgets VALUES ('groceries')")
        db.execute("""CREATE TABLE budget_notification_state (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            budget_id TEXT NOT NULL,
            period_start TEXT NOT NULL,
            threshold_percent INTEGER NOT NULL CHECK(threshold_percent IN (80,100)),
            scheduled_at TEXT NOT NULL,
            UNIQUE(budget_id, period_start, threshold_percent),
            FOREIGN KEY(budget_id) REFERENCES budgets(id) ON DELETE RESTRICT
        )""")
        db.executemany(
            "INSERT INTO budget_notification_state(budget_id,period_start,threshold_percent,scheduled_at) VALUES(?,?,?,?)",
            [
                ("groceries", "2026-12-01", 80, "2026-12-05T12:00:00Z"),
                ("groceries", "2026-12-01", 100, "2026-12-05T12:01:00Z"),
            ],
        )
        db.execute("""CREATE TABLE budget_notification_state_v18 (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            budget_id TEXT NOT NULL,
            period_start TEXT NOT NULL,
            threshold_percent INTEGER NOT NULL CHECK(threshold_percent BETWEEN 1 AND 100),
            scheduled_at TEXT NOT NULL,
            UNIQUE(budget_id, period_start, threshold_percent),
            FOREIGN KEY(budget_id) REFERENCES budgets(id) ON DELETE RESTRICT
        )""")
        db.execute("""INSERT INTO budget_notification_state_v18
            (id,budget_id,period_start,threshold_percent,scheduled_at)
            SELECT id,budget_id,period_start,threshold_percent,scheduled_at
            FROM budget_notification_state""")
        db.execute("DROP TABLE budget_notification_state")
        db.execute("ALTER TABLE budget_notification_state_v18 RENAME TO budget_notification_state")
        self.assertEqual(
            db.execute("SELECT threshold_percent FROM budget_notification_state ORDER BY threshold_percent").fetchall(),
            [(80,), (100,)],
        )
        db.executemany(
            "INSERT INTO budget_notification_state(budget_id,period_start,threshold_percent,scheduled_at) VALUES(?,?,?,?)",
            [
                ("groceries", "2026-12-01", 70, "2026-12-05T12:02:00Z"),
                ("groceries", "2026-12-01", 90, "2026-12-05T12:03:00Z"),
            ],
        )
        with self.assertRaises(sqlite3.IntegrityError):
            db.execute(
                "INSERT INTO budget_notification_state(budget_id,period_start,threshold_percent,scheduled_at) VALUES(?,?,?,?)",
                ("groceries", "2026-12-01", 70, "2026-12-05T12:04:00Z"),
            )
        for invalid in (0, 101):
            with self.assertRaises(sqlite3.IntegrityError):
                db.execute(
                    "INSERT INTO budget_notification_state(budget_id,period_start,threshold_percent,scheduled_at) VALUES(?,?,?,?)",
                    ("groceries", "2026-12-01", invalid, "2026-12-05T12:05:00Z"),
                )
        self.assertEqual(db.execute("PRAGMA foreign_key_check").fetchall(), [])

    def test_threshold_preferences_feed_notification_generation_and_deduplication(self):
        settings = SETTINGS.read_text()
        app = APP.read_text()
        self.assertIn("budgetWarningPercent: _budgetWarningPercent", settings)
        self.assertIn("budgetLimitPercent: _budgetLimitPercent", settings)
        self.assertIn("int.parse(alert['threshold_percent']!)", app)
        self.assertIn("INSERT OR IGNORE INTO budget_notification_state", app)
        self.assertIn("warningThreshold", app)
        self.assertIn("limitThreshold", app)

    def test_dart_migration_test_covers_v17_v18_and_current_v19_migrations(self):
        source = DART_MIGRATION_TEST.read_text()
        self.assertIn("upgrade from v17 widens budget notification thresholds to 1..100", source)
        self.assertIn("FinanceSchema.migrate(database, 17, 18)", source)
        self.assertIn("upgrade from v18 seeds built-in categories", source)
        self.assertIn("FinanceSchema.migrate(database, 18, 19)", source)
        self.assertIn("FinanceSchema.migrate(database, 19, 19)", source)

    def test_primary_finance_and_import_routes_are_registered(self):
        source = ROUTER.read_text()
        for route in [
            "'/dashboard'", "'/transactions'", "'/transaction/new/:kind'",
            "'/accounts'", "'/categories'", "'/budgets'", "'/ledger'",
            "'/recurring'", "'/reports'", "'/transactions/import-sms'",
            "'/transactions/import-trackwallet'", "'/profiles/backup/export'",
            "'/profiles/backup/restore'", "'/security/recovery'",
        ]:
            self.assertIn(route, source)


if __name__ == "__main__":
    unittest.main()
