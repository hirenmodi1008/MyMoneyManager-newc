import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FACTORY = (ROOT / "lib/core/database/sqlcipher_profile_database_factory.dart").read_text(
    encoding="utf-8"
)
RECOVERY_SCREEN = (
    ROOT / "lib/features/profiles/presentation/profile_restore_recovery_screen.dart"
).read_text(encoding="utf-8")
BACKUP_RESTORE_SCREEN = (
    ROOT / "lib/features/profiles/presentation/profile_backup_restore_screen.dart"
).read_text(encoding="utf-8")


class SqlCipherRestoreArtifactInventoryContractTests(unittest.TestCase):
    def test_inventory_scans_stage_rollback_and_sqlite_sidecars(self):
        self.assertIn("Future<List<RestoreDatabaseFileArtifact>> inspectRestoreArtifacts()", FACTORY)
        self.assertIn("restore-(stage|rollback)", FACTORY)
        self.assertIn("wal|shm|journal", FACTORY)
        self.assertIn("root.list(followLinks: false)", FACTORY)

    def test_profile_open_fails_closed_when_restore_artifacts_exist(self):
        start = FACTORY.index("Future<ProfileDatabaseHandle> _openAndRegister(")
        end = FACTORY.index("Future<void> createEmpty(", start)
        opening = FACTORY[start:end]
        self.assertIn("_ensureNoInterruptedRestoreArtifacts(profileId)", opening)
        self.assertLess(
            opening.index("_ensureNoInterruptedRestoreArtifacts(profileId)"),
            opening.index("cipher.openDatabase("),
        )

    def test_create_delete_and_restore_do_not_mutate_around_orphaned_artifacts(self):
        self.assertIn("_ensureNoInterruptedRestoreArtifacts(profileId)", FACTORY)
        self.assertIn("Profile database has interrupted restore artifacts", FACTORY)

    def test_recovery_screen_lists_artifacts_without_cleanup_actions(self):
        self.assertIn("inspectRestoreArtifacts()", RECOVERY_SCREEN)
        self.assertIn("Database restore files requiring manual review", RECOVERY_SCREEN)
        self.assertIn("Do not delete or rename these files.", RECOVERY_SCREEN)

    def test_backup_restore_preflight_blocks_when_file_artifacts_exist(self):
        self.assertIn("inspectRestoreArtifacts()", BACKUP_RESTORE_SCREEN)
        self.assertIn("Interrupted SQLCipher restore files need manual review", BACKUP_RESTORE_SCREEN)


if __name__ == "__main__":
    unittest.main()
