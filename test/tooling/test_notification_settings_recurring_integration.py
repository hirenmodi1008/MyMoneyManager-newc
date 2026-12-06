from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class NotificationSettingsRecurringIntegrationTests(unittest.TestCase):
    def test_recurring_screen_uses_canonical_settings_route(self):
        source = (ROOT / "lib/features/finance/presentation/recurring_screen.dart").read_text()
        self.assertIn("context.push('/notifications/settings')", source)
        self.assertIn("await _refresh();", source)
        self.assertNotIn("Future<void> _openNotificationPreferences() async {\n    if (_repo == null) return;", source)

    def test_settings_save_uses_profile_guarded_repository(self):
        source = (ROOT / "lib/features/finance/presentation/notification_settings_screen.dart").read_text()
        self.assertIn("RecurringRepository(ProfileId(profileId), database)", source)
        self.assertIn("repository.updateNotificationPreferences(", source)
        self.assertIn("refreshActiveProfile()", source)

    def test_repository_validates_preferences_before_persisting(self):
        source = (ROOT / "lib/features/finance/data/recurring_repository.dart").read_text()
        self.assertIn("Unsupported notification lead time.", source)
        self.assertIn("Daily summary time must use HH:mm.", source)
        self.assertIn("database.ownerProfileId != profileId", source)

    def test_recurring_mutations_reconcile_schedule_after_save(self):
        source = (ROOT / "lib/features/finance/presentation/recurring_screen.dart").read_text()
        self.assertIn("await _repo!.setActive(rule['id'] as String, !active);", source)
        self.assertIn("await _repo!.delete(rule['id'] as String);", source)
        self.assertIn("await _repo!.updateNextDueAt(rule['id'] as String, next);", source)
        self.assertIn("notificationRuntime.refreshActiveProfile()", source)


if __name__ == "__main__":
    unittest.main()
