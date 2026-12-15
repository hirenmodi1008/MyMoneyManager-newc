import sqlite3
import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCHEMA = ROOT / "lib/core/database/finance_schema.dart"
APP = ROOT / "lib/app/app.dart"
PLANNER = ROOT / "lib/features/finance/notifications/notification_schedule_planner.dart"
RUNTIME = ROOT / "lib/features/finance/notifications/notification_runtime.dart"
COORDINATOR = ROOT / "lib/features/finance/notifications/notification_reconciliation_coordinator.dart"
GATEWAY = ROOT / "lib/features/finance/notifications/flutter_local_notifications_gateway.dart"
BUDGETS_UI = ROOT / "lib/features/finance/presentation/budgets_screen.dart"
TRANSACTION_ENTRY = ROOT / "lib/features/finance/presentation/transaction_entry_screen.dart"
QUICK_ENTRY = ROOT / "lib/features/finance/presentation/quick_entry_sheet.dart"
HISTORY_UI = ROOT / "lib/features/finance/presentation/transaction_history_screen.dart"
TRACKWALLET_IMPORT = ROOT / "lib/features/finance/presentation/trackwallet_import_screen.dart"
BANK_SMS_IMPORT = ROOT / "lib/features/finance/presentation/bank_sms_import_screen.dart"


class BudgetThresholdNotificationTests(unittest.TestCase):
    def test_current_schema_v19_persists_unique_period_threshold_state(self):
        source = SCHEMA.read_text()
        self.assertIn("static const version = 19;", source)
        self.assertIn("CREATE TABLE budget_notification_state", source)
        self.assertIn("CREATE TABLE IF NOT EXISTS budget_notification_state", source)
        self.assertIn("UNIQUE(budget_id, period_start, threshold_percent)", source)
        self.assertIn("threshold_percent BETWEEN 1 AND 100", source)

    def test_fresh_and_upgrade_state_tables_enforce_unique_threshold_rows(self):
        source = SCHEMA.read_text()
        definitions = re.findall(
            r"CREATE TABLE(?: IF NOT EXISTS)? budget_notification_state \((.*?)\n\s*\)",
            source,
            re.S,
        )
        self.assertEqual(len(definitions), 2)
        self.assertIn("threshold_percent BETWEEN 1 AND 100", definitions[0])
        self.assertIn("threshold_percent IN (80,100)", definitions[1])
        for definition in definitions:
            db = sqlite3.connect(":memory:")
            self.addCleanup(db.close)
            db.execute("CREATE TABLE budgets(id TEXT PRIMARY KEY)")
            db.execute("CREATE TABLE budget_notification_state (" + definition + ")")
            db.execute("INSERT INTO budgets VALUES ('food')")
            row = ("food", "2026-12-01", 80, "2026-12-05T12:00:00Z")
            db.execute(
                "INSERT INTO budget_notification_state "
                "(budget_id,period_start,threshold_percent,scheduled_at) "
                "VALUES (?,?,?,?)", row,
            )
            with self.assertRaises(sqlite3.IntegrityError):
                db.execute(
                    "INSERT INTO budget_notification_state "
                    "(budget_id,period_start,threshold_percent,scheduled_at) "
                    "VALUES (?,?,?,?)", row,
                )
            if "BETWEEN 1 AND 100" in definition:
                db.execute(
                    "INSERT INTO budget_notification_state "
                    "(budget_id,period_start,threshold_percent,scheduled_at) "
                    "VALUES (?,?,?,?)",
                    ("food", "2026-12-01", 70, "2026-12-05T12:00:00Z"),
                )
                db.execute(
                    "INSERT INTO budget_notification_state "
                    "(budget_id,period_start,threshold_percent,scheduled_at) "
                    "VALUES (?,?,?,?)",
                    ("food", "2026-12-01", 90, "2026-12-05T12:00:00Z"),
                )
            else:
                with self.assertRaises(sqlite3.IntegrityError):
                    db.execute(
                        "INSERT INTO budget_notification_state "
                        "(budget_id,period_start,threshold_percent,scheduled_at) "
                        "VALUES (?,?,?,?)",
                        ("food", "2026-12-01", 90, "2026-12-05T12:00:00Z"),
                    )

    def test_budget_alert_query_is_scoped_to_active_current_period_budgets(self):
        source = APP.read_text()
        self.assertIn("period_start <= ? AND period_end > ?", source)
        self.assertIn("currency_code = ?", source)
        self.assertIn("kind = 'expense'", source)
        self.assertIn("AND (? IS NULL OR category_id = ?)", source)

    def test_pending_alert_is_revalidated_against_current_spend_before_retention(self):
        source = APP.read_text()
        self.assertIn("budget.period_end", source)
        self.assertIn("final stillReached = limit > 0", source)
        self.assertIn("if (!stillReached) continue;", source)
        self.assertIn("BigInt.from(limit) * BigInt.from(threshold)", source)

    def test_alerts_use_exact_integer_threshold_comparison(self):
        source = APP.read_text()
        self.assertIn("BigInt.from(spent) * BigInt.from(100)", source)
        self.assertIn("BigInt.from(limit) * BigInt.from(warningThreshold)", source)
        self.assertIn("BigInt.from(limit) * BigInt.from(limitThreshold)", source)

    def test_alert_identity_contains_budget_period_and_threshold(self):
        source = APP.read_text()
        self.assertIn("'budget:${budget['id']}:$periodStart:$threshold'", source)
        self.assertIn("budget_notification_state", source)
        self.assertIn("INSERT OR IGNORE INTO budget_notification_state", source)

    def test_notification_planner_uses_threshold_alert_instant_not_lead_time(self):
        source = PLANNER.read_text()
        self.assertIn("reminderKind == 'budget_threshold'", source)
        self.assertIn("? dueLocal", source)
        self.assertIn("kind: notificationKind", source)

    def test_runtime_acknowledges_only_alerts_still_pending_in_os(self):
        source = RUNTIME.read_text()
        self.assertIn("pending.contains(item.id)", source)
        self.assertIn("await acknowledge(accepted)", source)

    def test_queued_budget_alerts_are_retained_without_being_rescheduled(self):
        source = PLANNER.read_text()
        self.assertIn("budget_alert_queued", source)
        self.assertIn("retainedIds.add(notificationId)", source)
        self.assertIn("previouslyScheduledIds.contains(notificationId)", source)
        self.assertIn("managedIds.union(previouslyScheduledIds).difference(desiredIds)", source)

    def test_reconciliation_verifies_retained_pending_alerts_as_desired(self):
        source = COORDINATOR.read_text()
        self.assertIn("plan.desiredIds.difference(remainingIds)", source)
        self.assertIn("remainingIds.difference(plan.desiredIds)", source)

    def test_native_notification_uses_generic_privacy_safe_threshold_text(self):
        source = GATEWAY.read_text()
        self.assertIn("'Budget limit alert'", source)
        self.assertIn("A budget has reached $threshold% of its limit.", source)
        self.assertNotIn("budgetName", source)
        self.assertNotIn("spent_minor", source)

    def test_period_currency_and_category_scoped_thresholds(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE budgets(
                id TEXT, name TEXT, period_start TEXT, period_end TEXT,
                amount_minor INTEGER, currency_code TEXT, category_id TEXT,
                is_archived INTEGER
            );
            CREATE TABLE money_transactions(
                id TEXT, kind TEXT, amount_minor INTEGER, currency_code TEXT,
                occurred_at TEXT, category_id TEXT, is_deleted INTEGER
            );
            INSERT INTO budgets VALUES
                ('inr_food','Food','2026-12-01','2027-01-01',10000,'INR','food',0),
                ('usd_food','Food USD','2026-12-01','2027-01-01',10000,'USD','food',0),
                ('archived','Archived','2026-12-01','2027-01-01',10000,'INR','food',1),
                ('expired','Expired','2026-11-01','2026-12-01',10000,'INR','food',0);
            INSERT INTO money_transactions VALUES
                ('a','expense',8000,'INR','2026-12-05','food',0),
                ('b','expense',5000,'USD','2026-12-05','food',0),
                ('c','expense',9000,'INR','2026-12-05','travel',0),
                ('d','income',9000,'INR','2026-12-05','food',0),
                ('e','expense',9000,'INR','2026-12-05','food',1);
        """)
        active = db.execute("""
            SELECT id, amount_minor, currency_code, category_id,
                   period_start, period_end
            FROM budgets
            WHERE is_archived = 0
              AND period_start <= ?
              AND period_end > ?
        """, ("2026-12-05", "2026-12-05")).fetchall()
        totals = {}
        for budget_id, limit, currency, category, start, end in active:
            spent = db.execute("""
                SELECT COALESCE(SUM(amount_minor),0)
                FROM money_transactions
                WHERE is_deleted = 0 AND kind = 'expense'
                  AND currency_code = ?
                  AND occurred_at >= ? AND occurred_at < ?
                  AND (? IS NULL OR category_id = ?)
            """, (currency, start, end, category, category)).fetchone()[0]
            totals[budget_id] = spent
        self.assertEqual(totals, {"inr_food": 8000, "usd_food": 5000})

    def test_budget_mutations_refresh_the_active_notification_schedule(self):
        self.assertIn("notificationRuntime.refreshActiveProfile()", BUDGETS_UI.read_text())

    def test_manual_and_quick_transactions_refresh_budget_alerts(self):
        self.assertIn("notificationRuntime.refreshActiveProfile()", TRANSACTION_ENTRY.read_text())
        self.assertIn("notificationRuntime.refreshActiveProfile()", QUICK_ENTRY.read_text())

    def test_transaction_deletion_and_imports_refresh_budget_alerts(self):
        self.assertEqual(HISTORY_UI.read_text().count("notificationRuntime.refreshActiveProfile()"), 2)
        self.assertIn("notificationRuntime.refreshActiveProfile()", TRACKWALLET_IMPORT.read_text())
        self.assertIn("notificationRuntime.refreshActiveProfile()", BANK_SMS_IMPORT.read_text())

    def test_threshold_boundaries_are_80_and_100_percent_without_rounding(self):
        def reached(spent, limit):
            return [
                threshold for threshold in (80, 100)
                if spent * 100 >= limit * threshold
            ]

        self.assertEqual(reached(7999, 10000), [])
        self.assertEqual(reached(8000, 10000), [80])
        self.assertEqual(reached(9999, 10000), [80])
        self.assertEqual(reached(10000, 10000), [80, 100])
        self.assertEqual(reached(12500, 10000), [80, 100])

    def test_alert_state_unique_key_prevents_duplicate_queue_records(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("""
            CREATE TABLE budget_notification_state(
                budget_id TEXT, period_start TEXT, threshold_percent INTEGER,
                scheduled_at TEXT,
                UNIQUE(budget_id, period_start, threshold_percent)
            )
        """)
        row = ("food", "2026-12-01", 80, "2026-12-05T12:00:00Z")
        db.execute("INSERT OR IGNORE INTO budget_notification_state VALUES(?,?,?,?)", row)
        db.execute("INSERT OR IGNORE INTO budget_notification_state VALUES(?,?,?,?)", row)
        self.assertEqual(
            db.execute("SELECT COUNT(*) FROM budget_notification_state").fetchone()[0],
            1,
        )


if __name__ == "__main__":
    unittest.main()
