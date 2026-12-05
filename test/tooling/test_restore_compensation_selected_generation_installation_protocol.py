from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_selected_generation_installation_protocol.dart"


class SelectedGenerationInstallationProtocolContract(unittest.TestCase):
    def test_requires_approved_authorization_and_fresh_authentication(self):
        source = SOURCE.read_text()
        self.assertIn("authorization.canPrepareInstallationProtocol", source)
        self.assertIn("freshEvidence.selectedGeneration.fullyAuthenticated", source)
        self.assertIn("freshEvidence.readiness", source)

    def test_requires_exact_five_snapshot_preservation_journal(self):
        source = SOURCE.read_text()
        self.assertIn("snapshots.length != 5", source)
        self.assertIn("liveReceiptsPreserved", source)
        self.assertIn("preserveLiveDatabase", source)
        self.assertIn("preserveLiveReceipts", source)

    def test_operation_order_receipts_then_database_then_verify(self):
        source = SOURCE.read_text()
        receipts = source.index("operation: CompensationTransactionOperation.installSelectedReceipts")
        database = source.index("operation: CompensationTransactionOperation.installSelectedDatabase")
        verify = source.index("operation: CompensationTransactionOperation.verifySelectedGeneration")
        self.assertLess(receipts, database)
        self.assertLess(database, verify)

    def test_binds_selected_source_to_exact_fingerprint_and_profile(self):
        source = SOURCE.read_text()
        self.assertIn("_sameFingerprint(sourceFingerprint, freshEvidence.selectedFingerprint)", source)
        self.assertIn("candidate.profileId == plan.profileId", source)
        self.assertIn("candidate.markerDigest == plan.markerDigest", source)
        self.assertIn("sourceDatabasePath: sourceFingerprint.databasePath", source)

    def test_plan_digest_covers_order_and_source_identity(self):
        source = SOURCE.read_text()
        self.assertIn("transactionPlanSha256", source)
        self.assertIn("planCanonical", source)
        self.assertIn("step.operation.name", source)
        self.assertIn("sourceFingerprint.databaseSha256", source)

    def test_plan_never_authorizes_actual_execution_or_mutation(self):
        source = SOURCE.read_text()
        self.assertIn("canExecute => false", source)
        self.assertIn("canMutateCanonicalFiles => false", source)
        self.assertIn("canRollback => false", source)
        self.assertIn("canUnlockProfile => false", source)
        self.assertIn("canDeleteArtifacts => false", source)

    def test_protocol_is_planning_only(self):
        source = SOURCE.read_text()
        for forbidden in ("rename(", "delete(", "writeAsBytes(", "promoteStagedFileNoReplace", "executeNext("):
            self.assertNotIn(forbidden, source)


if __name__ == "__main__":
    unittest.main()
