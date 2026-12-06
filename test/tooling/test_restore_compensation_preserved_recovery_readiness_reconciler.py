from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_preserved_recovery_readiness_reconciler.dart"


class PreservedRecoveryReadinessReconcilerContract(unittest.TestCase):
    def test_cross_checks_plan_and_preservation_receipt(self):
        source = SOURCE.read_text()
        self.assertIn("preservedArtifacts.sourceFingerprint", source)
        self.assertIn("_sameFingerprint", source)
        self.assertIn("plan.liveFingerprint", source)

    def test_cross_checks_crypto_authentication_and_receipt_manifest(self):
        source = SOURCE.read_text()
        self.assertIn("authentication.verified", source)
        self.assertIn("authentication.receiptManifestSha256", source)
        self.assertIn("authenticatedAttachmentCount", source)
        self.assertIn("authenticatedReceiptCount", source)

    def test_requires_exact_five_snapshot_two_operation_journal(self):
        source = SOURCE.read_text()
        self.assertIn("snapshots.length != 5", source)
        self.assertIn("preserveLiveDatabase", source)
        self.assertIn("preserveLiveReceipts", source)
        self.assertIn("liveReceiptsPreserved", source)

    def test_checks_staged_paths_do_not_overlap_canonical_paths(self):
        source = SOURCE.read_text()
        self.assertIn("_overlap(preservedArtifacts.databasePath", source)
        self.assertIn("_overlap(preservedArtifacts.receiptsBundlePath", source)
        self.assertIn("p.isWithin", source)

    def test_never_authorizes_install_unlock_or_cleanup(self):
        source = SOURCE.read_text()
        self.assertIn("canProceedToSelectedGenerationInstallation => false", source)
        self.assertIn("canExecuteRecovery => false", source)
        self.assertIn("canUnlockProfile => false", source)
        self.assertIn("canDeleteArtifacts => false", source)

    def test_reconciler_is_read_only(self):
        source = SOURCE.read_text()
        for forbidden in ("rename(", "delete(", "writeAsBytes(", "promoteStagedFileNoReplace"):
            self.assertNotIn(forbidden, source)


if __name__ == "__main__":
    unittest.main()
