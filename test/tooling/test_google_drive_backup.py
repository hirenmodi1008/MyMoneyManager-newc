from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class GoogleDriveBackupTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_dependencies_include_google_sign_in_and_http(self):
        pubspec = self.read("pubspec.yaml")
        self.assertIn("google_sign_in: ^7.2.0", pubspec)
        self.assertIn("http: ^1.6.0", pubspec)

    def test_drive_scope_is_narrow_file_scope(self):
        source = self.read("lib/core/backup/google_drive_backup_service.dart")
        self.assertIn("https://www.googleapis.com/auth/drive.file", source)
        self.assertNotIn("https://www.googleapis.com/auth/drive'", source)
        self.assertIn("authorizeScopes(", source)

    def test_only_encrypted_backup_bytes_are_uploaded(self):
        source = self.read("lib/features/profiles/presentation/profile_backup_export_screen.dart")
        self.assertIn("coordinator.createBackup(", source)
        self.assertIn("bytes: backupBytes", source)
        self.assertIn("GoogleDriveBackupService().uploadEncryptedBackup(", source)

    def test_drive_upload_uses_private_user_drive_root_and_mmbak_extension(self):
        source = self.read("lib/core/backup/google_drive_backup_service.dart")
        self.assertIn("'parents': ['root']", source)
        self.assertIn("fileName.endsWith('.mmbak')", source)
        self.assertIn("uploadType=multipart", source)
        self.assertIn("Authorization': 'Bearer $token'", source)

    def test_ui_exposes_separate_local_and_google_drive_actions(self):
        source = self.read("lib/features/profiles/presentation/profile_backup_export_screen.dart")
        self.assertIn("Create encrypted backup", source)
        self.assertIn("Back up to Google Drive", source)
        self.assertIn("_export(uploadToGoogleDrive: true)", source)

    def test_client_ids_are_build_configuration_values_not_hardcoded_secrets(self):
        source = self.read("lib/core/backup/google_drive_backup_service.dart")
        self.assertIn("String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID')", source)
        self.assertIn("String.fromEnvironment('GOOGLE_CLIENT_ID')", source)
        self.assertNotIn("AIza", source)


if __name__ == "__main__":
    unittest.main()
