from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class BackupReminderTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_weekly_and_monthly_reminder_options_exist(self):
        source = self.read("lib/core/backup/backup_reminder_service.dart")
        self.assertIn("enum BackupReminderCadence { weekly, monthly }", source)
        self.assertIn("cadence == BackupReminderCadence.weekly", source)
        self.assertIn("_monthlyDate(now, index, hour, minute)", source)

    def test_reminder_is_local_notification_not_background_backup(self):
        source = self.read("lib/core/backup/backup_reminder_service.dart")
        self.assertIn("Schedules local reminders to create a backup manually", source)
        self.assertIn("This intentionally does not run backup export", source)
        self.assertNotIn("uploadEncryptedBackup", source)
        self.assertNotIn("createBackup(", source)

    def test_only_owned_backup_notification_ids_are_cancelled(self):
        source = self.read("lib/core/backup/backup_reminder_service.dart")
        self.assertIn("'notification_ids': schedules.map((item) => item.id).toList()", source)
        self.assertIn("config['notification_ids']", source)
        self.assertNotIn("pendingIdsForProfile(profileId)", source)

    def test_schedule_is_bounded_and_profile_scoped(self):
        source = self.read("lib/core/backup/backup_reminder_service.dart")
        self.assertIn("index <= 12", source)
        self.assertIn("'profile_id': profileId", source)
        self.assertIn("backup-reminder:$profileId:$dateKey", source)

    def test_monthly_dates_clamp_to_last_day_of_shorter_month(self):
        source = self.read("lib/core/backup/backup_reminder_service.dart")
        self.assertIn("_monthlyDate(now, index, hour, minute)", source)
        self.assertIn("now.day > lastDay ? lastDay : now.day", source)

    def test_export_screen_exposes_schedule_and_cancel_actions(self):
        source = self.read("lib/features/profiles/presentation/profile_backup_export_screen.dart")
        self.assertIn("Schedule backup reminder", source)
        self.assertIn("Cancel backup reminders", source)
        self.assertIn("BackupReminderService().configure(", source)
        self.assertIn("BackupReminderService().cancel(profileId)", source)

    def test_notification_content_explains_manual_backup(self):
        source = self.read("lib/features/finance/notifications/flutter_local_notifications_gateway.dart")
        self.assertIn("Time to back up your finances", source)
        self.assertIn("create an encrypted profile backup", source)


if __name__ == "__main__":
    unittest.main()
