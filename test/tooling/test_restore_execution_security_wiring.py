from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class RestoreExecutionSecurityWiringTests(unittest.TestCase):
    def test_restore_ui_uses_session_closed_commit_coordinator(self):
        source = (ROOT / "lib/features/profiles/presentation/profile_backup_restore_screen.dart").read_text()
        self.assertIn("ProfileRestoreExecutionCoordinator(", source)
        self.assertIn("DatabaseSessionRestoreLifecycle(scope.databaseSession)", source)
        self.assertIn("BackupRestoreCommitterAdapter(", source)
        self.assertIn("BackupRestoreCommitCoordinator(databaseFactory: scope.databaseFactory)", source)

    def test_recovery_ui_rechecks_state_and_requires_explicit_rollback_confirmation(self):
        source = (ROOT / "lib/features/profiles/presentation/profile_restore_recovery_screen.dart").read_text()
        self.assertIn("finalItems.where(", source)
        self.assertIn("Recovery artifacts changed before execution", source)
        self.assertIn("userExplicitlyConfirmed: true", source)
        self.assertIn("await scope.databaseSession.openProfile(", source)

    def test_native_journal_preparation_does_not_unlock_execution_gate(self):
        readiness = (ROOT / "lib/core/backup/restore_compensation_rollback_readiness_verifier.dart").read_text()
        approval = (ROOT / "lib/core/backup/restore_compensation_execution_approval.dart").read_text()
        self.assertIn("journalDurablyPersisted: false", readiness)
        self.assertIn("journalDurablyPersisted &&", approval)


if __name__ == "__main__":
    unittest.main()
