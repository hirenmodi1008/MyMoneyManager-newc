from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "lib/app/app.dart"
PLANNER = ROOT / "lib/features/finance/notifications/notification_schedule_planner.dart"
GATEWAY = ROOT / "lib/features/finance/notifications/flutter_local_notifications_gateway.dart"
SETTINGS = ROOT / "lib/features/finance/presentation/notification_settings_screen.dart"


class LedgerDueDateNotificationIntegrationTests(unittest.TestCase):
    def test_profile_snapshot_loads_only_active_party_entries_with_remaining_balance(self):
        source = APP.read_text()
        start = source.index("final ledgerDueRows = await database.rawQuery")
        end = source.index("final notificationRules", start)
        query = source[start:end]
        self.assertIn("JOIN ledger_parties p ON p.id = e.party_id", query)
        self.assertIn("p.is_archived = 0", query)
        self.assertIn("e.due_date IS NOT NULL", query)
        self.assertIn("e.amount_minor > e.settled_minor", query)
        self.assertIn("'reminder_kind': 'ledger_due'", source)
        self.assertIn("rules: notificationRules", source)

    def test_planner_keeps_ledger_reminders_in_profile_managed_schedule(self):
        source = PLANNER.read_text()
        self.assertIn("reminderKind == 'ledger_due'", source)
        self.assertIn("payload['entry_id']", source)
        self.assertIn("kind: notificationKind", source)
        self.assertIn("reminder:$profileId:$ruleId", source)

    def test_lock_screen_notification_does_not_expose_party_or_amount(self):
        source = GATEWAY.read_text()
        self.assertIn("'Ledger payment due'", source)
        self.assertIn("A customer or supplier entry is approaching its due date.", source)
        self.assertNotIn("party_name", source)
        self.assertNotIn("amount_minor", source)

    def test_settings_explain_ledger_due_reminder_controls(self):
        source = SETTINGS.read_text()
        self.assertIn("Ledger due-date reminders use the same reminder switch", source)
        self.assertIn("Only entries with a due date and an outstanding balance are scheduled.", source)

    def test_ledger_mutations_trigger_notification_reconciliation(self):
        source = (ROOT / "lib/features/finance/presentation/ledger_screen.dart").read_text()
        self.assertIn("Future<void> _refreshLedgerDueNotifications()", source)
        self.assertGreaterEqual(source.count("await _refreshLedgerDueNotifications();"), 4)
        self.assertIn("notificationRuntime.refreshActiveProfile()", source)


if __name__ == "__main__":
    unittest.main()
