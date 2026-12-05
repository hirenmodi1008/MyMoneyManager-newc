import sqlite3
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FINANCE = ROOT / "lib/features/finance/data/finance_repositories.dart"
RECURRING = ROOT / "lib/features/finance/data/recurring_repository.dart"
APP = ROOT / "lib/app/app.dart"
SCREEN = ROOT / "lib/features/finance/presentation/recurring_screen.dart"


class RecurringDependencySafetyTests(unittest.TestCase):
    def test_account_archive_guard_checks_source_and_destination_rules(self):
        source = FINANCE.read_text()
        self.assertIn(
            "Pause or delete active recurring reminders using this account before archiving it.",
            source,
        )
        self.assertIn(
            "is_active = 1 AND (account_id = ? OR destination_account_id = ?)",
            source,
        )
        self.assertIn("await database.transaction((txn) async {", source)

    def test_category_archive_guard_checks_active_recurring_rules(self):
        source = FINANCE.read_text()
        self.assertIn(
            "Pause or delete active recurring reminders using this category before archiving it.",
            source,
        )
        self.assertIn("category_id = ? AND is_active = 1", source)

    def test_resume_validates_source_destination_and_category(self):
        source = RECURRING.read_text()
        self.assertIn("Future<void> setActive(String id, bool active)", source)
        self.assertIn("source.is_archived AS source_archived", source)
        self.assertIn("destination.is_archived AS destination_archived", source)
        self.assertIn("c.kind AS category_kind", source)
        self.assertIn("rule['source_currency'] != rule['currency_code']", source)
        self.assertIn("rule['category_kind'] != rule['kind']", source)

    def test_notification_loader_filters_invalid_recurring_dependencies(self):
        source = APP.read_text()
        self.assertIn("FROM recurring_rules r", source)
        self.assertIn("source.is_archived = 0", source)
        self.assertIn("destination.is_archived = 0", source)
        self.assertIn("c.is_archived = 0", source)
        self.assertIn("c.kind = r.kind", source)

    def test_notification_dependency_query_excludes_archived_or_mismatched_links(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE accounts(id TEXT, is_archived INTEGER);
            CREATE TABLE categories(id TEXT, kind TEXT, is_archived INTEGER);
            CREATE TABLE recurring_rules(
                id TEXT, kind TEXT, account_id TEXT,
                destination_account_id TEXT, category_id TEXT,
                is_active INTEGER
            );
            INSERT INTO accounts VALUES
                ('cash',0), ('bank',0), ('closed',1);
            INSERT INTO categories VALUES
                ('food','expense',0), ('salary','income',0),
                ('old_food','expense',1), ('wrong_kind','income',0);
            INSERT INTO recurring_rules VALUES
                ('valid_expense','expense','cash',NULL,'food',1),
                ('valid_transfer','transfer','cash','bank',NULL,1),
                ('archived_source','expense','closed',NULL,'food',1),
                ('archived_destination','transfer','cash','closed',NULL,1),
                ('archived_category','expense','cash',NULL,'old_food',1),
                ('wrong_category','expense','cash',NULL,'wrong_kind',1),
                ('valid_paused','expense','cash',NULL,'food',0);
        """)
        sql = """
            SELECT r.id
            FROM recurring_rules r
            JOIN accounts source ON source.id = r.account_id
            LEFT JOIN accounts destination
              ON destination.id = r.destination_account_id
            LEFT JOIN categories c ON c.id = r.category_id
            WHERE source.is_archived = 0
              AND (r.destination_account_id IS NULL OR destination.is_archived = 0)
              AND (
                (r.kind = 'transfer' AND r.category_id IS NULL)
                OR
                (r.kind IN ('income','expense')
                  AND c.id IS NOT NULL
                  AND c.is_archived = 0
                  AND c.kind = r.kind)
              )
        """
        self.assertEqual(
            {row[0] for row in db.execute(sql)},
            {"valid_expense", "valid_transfer", "valid_paused"},
        )

    def test_recurring_screen_reconciles_after_rule_changes(self):
        source = SCREEN.read_text()
        self.assertIn("notificationRuntime.refreshActiveProfile()", source)
        self.assertIn("await _refresh();", source)


    def test_account_archive_reference_query_blocks_both_transfer_ends(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE recurring_rules(
                id TEXT, account_id TEXT, destination_account_id TEXT,
                is_active INTEGER
            );
            INSERT INTO recurring_rules VALUES
                ('income','cash',NULL,1),
                ('transfer','bank','cash',1),
                ('paused','cash',NULL,0);
        """)
        sql = """
            SELECT id FROM recurring_rules
            WHERE is_active = 1
              AND (account_id = ? OR destination_account_id = ?)
            LIMIT 1
        """
        self.assertEqual(db.execute(sql, ("cash", "cash")).fetchone()[0], "income")
        self.assertEqual(db.execute(sql, ("bank", "bank")).fetchone()[0], "transfer")
        self.assertIsNone(db.execute(sql, ("other", "other")).fetchone())

    def test_category_archive_reference_query_ignores_paused_rules(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE recurring_rules(
                id TEXT, category_id TEXT, is_active INTEGER
            );
            INSERT INTO recurring_rules VALUES
                ('active','food',1), ('paused','food',0);
        """)
        sql = """
            SELECT id FROM recurring_rules
            WHERE category_id = ? AND is_active = 1 LIMIT 1
        """
        self.assertEqual(db.execute(sql, ("food",)).fetchone()[0], "active")
        self.assertIsNone(db.execute(sql, ("unused",)).fetchone())


if __name__ == "__main__":
    unittest.main()
