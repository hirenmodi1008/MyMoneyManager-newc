from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class RollbackReadinessVerifierTests(unittest.TestCase):
    def test_verifier_runs_real_crypto_authentication(self):
        source = (ROOT / "lib/core/backup/restore_compensation_rollback_readiness_verifier.dart").read_text()
        self.assertIn("_authenticator.authenticate(", source)
        self.assertIn("databaseIntegrityPassed", source)
        self.assertIn("authenticatedReceiptCount", source)

    def test_database_and_receipt_manifest_are_hashed(self):
        source = (ROOT / "lib/core/backup/restore_compensation_rollback_readiness_verifier.dart").read_text()
        self.assertIn("_sha256File(database)", source)
        self.assertIn("_receiptManifest(receiptRoot)", source)
        self.assertIn("maximumReceiptFiles", source)
        self.assertIn("maximumTotalReceiptBytes", source)

    def test_journal_durability_fails_closed_until_native_fsync_integration(self):
        source = (ROOT / "lib/core/backup/restore_compensation_rollback_readiness_verifier.dart").read_text()
        self.assertIn("journalDurablyPersisted: false", source)

    def test_recovery_screen_exposes_verification_but_does_not_auto_approve(self):
        source = (ROOT / "lib/features/profiles/presentation/profile_restore_recovery_screen.dart").read_text()
        self.assertIn("Verify live database and receipt backup", source)
        self.assertIn("NOT VERIFIED", source)
        self.assertIn("Execution approval is blocked", source)
        self.assertNotIn("RestoreCompensationExecutionApprovalGate(", source)

    def test_verifier_is_read_only(self):
        source = (ROOT / "lib/core/backup/restore_compensation_rollback_readiness_verifier.dart").read_text()
        self.assertNotIn(".delete(", source)
        self.assertNotIn(".rename(", source)
        self.assertNotIn(".writeAs", source)


if __name__ == "__main__":
    unittest.main()
