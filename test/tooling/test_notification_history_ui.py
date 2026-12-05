import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class NotificationHistoryUiTests(unittest.TestCase):
    def test_app_wires_journal_to_active_profile_database(self):
        source = (ROOT / "lib/app/app.dart").read_text()
        self.assertIn("SqlCipherNotificationOperationJournal", source)
        self.assertIn("_databaseSession.activeProfileId?.value", source)
        self.assertIn("_databaseSession.activeDatabaseHandle", source)
        self.assertIn("The requested profile database is not active.", source)

    def test_diagnostics_screen_loads_bounded_saved_history(self):
        source = (ROOT / "lib/features/finance/presentation/notification_diagnostics_screen.dart").read_text()
        self.assertIn("Saved notification history", source)
        self.assertIn("'notification_operation_log'", source)
        self.assertIn("orderBy: 'id DESC'", source)
        self.assertIn("limit: 100", source)
        self.assertIn("Unlock a profile to view its saved notification history.", source)

    def test_history_ui_displays_only_operation_metadata(self):
        source = (ROOT / "lib/features/finance/presentation/notification_diagnostics_screen.dart").read_text()
        for field in ("event['operation']", "event['outcome']", "event['occurred_at']", "event['item_count']"):
            self.assertIn(field, source)
        for forbidden in ("event['amount']", "event['account_name']", "event['payload']", "event['profile_id']"):
            self.assertNotIn(forbidden, source)

    def test_history_explains_schedule_acceptance_is_not_delivery_confirmation(self):
        source = (ROOT / "lib/features/finance/presentation/notification_diagnostics_screen.dart").read_text()
        self.assertIn("not proof that the operating system displayed a notification", source)


if __name__ == "__main__":
    unittest.main()
