from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class GoogleDriveBackupRestoreTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_drive_listing_is_limited_to_app_named_non_trashed_files(self):
        source = self.read("lib/core/backup/google_drive_backup_service.dart")
        self.assertIn("trashed = false and name contains 'my_money_manager_'", source)
        self.assertIn("!name.endsWith('.mmbak')", source)
        self.assertIn("'orderBy': 'createdTime desc'", source)

    def test_drive_list_uses_pagination_and_metadata_only_fields(self):
        source = self.read("lib/core/backup/google_drive_backup_service.dart")
        self.assertIn("pageToken", source)
        self.assertIn("nextPageToken,files(id,name,size,createdTime,mimeType)", source)
        self.assertIn("pageSize > 100", source)

    def test_download_fetches_media_with_bearer_authorization(self):
        source = self.read("lib/core/backup/google_drive_backup_service.dart")
        self.assertIn("'alt': 'media'", source)
        self.assertIn("'Authorization': 'Bearer $token'", source)
        self.assertIn("response.bodyBytes", source)
        self.assertIn("fileName.endsWith('.mmbak')", source)

    def test_drive_restore_reuses_existing_backup_authentication_and_staging(self):
        source = self.read("lib/features/profiles/presentation/profile_backup_restore_screen.dart")
        self.assertIn("GoogleDriveBackupService().listEncryptedBackups()", source)
        self.assertIn("GoogleDriveBackupService().downloadEncryptedBackup(", source)
        self.assertIn("await _inspectBackup(", source)
        self.assertIn("PasswordProtectedBackupService().open(", source)
        self.assertIn("BackupRestoreStager().stage(", source)

    def test_restore_from_drive_does_not_bypass_existing_confirmation(self):
        source = self.read("lib/features/profiles/presentation/profile_backup_restore_screen.dart")
        self.assertIn("Restore from Google Drive", source)
        self.assertIn("showDialog<bool>(", source)
        self.assertIn("Restore verified backup", source)
        self.assertIn("readiness.verifyAndCommit(", source)

    def test_local_backup_picker_remains_available(self):
        source = self.read("lib/features/profiles/presentation/profile_backup_restore_screen.dart")
        self.assertIn("FilePicker.platform.pickFiles(", source)
        self.assertIn("Select and verify backup", source)


if __name__ == "__main__":
    unittest.main()
