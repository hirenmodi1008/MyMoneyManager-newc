from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class ExecutionApprovalSourceTests(unittest.TestCase):
    def test_profile_bound_exact_confirmation_is_required(self):
        source = (ROOT / "lib/core/backup/restore_compensation_execution_approval.dart").read_text()
        self.assertIn("'APPROVE RESTORE ${profileId.value}'", source)
        self.assertIn("typedConfirmation != expectedPhrase", source)
        self.assertIn("!acknowledgeIrreversibleRisk", source)

    def test_fresh_authentication_is_required(self):
        source = (ROOT / "lib/core/backup/restore_compensation_execution_approval.dart").read_text()
        self.assertIn("FreshRecoveryAuthorizationStatus.authorizedForReviewOnly", source)
        self.assertIn("selectedGeneration!.fullyAuthenticated", source)

    def test_rollback_evidence_is_complete_and_bound(self):
        source = (ROOT / "lib/core/backup/restore_compensation_execution_approval.dart").read_text()
        for field in [
            "databaseAuthenticated",
            "receiptsAuthenticated",
            "databaseSha256",
            "databaseLength",
            "receiptManifestSha256",
            "journalDurablyPersisted",
            "stagingIsolated",
        ]:
            self.assertIn(field, source)
        self.assertIn("evidence.markerDigest != freshAuthorization.markerDigest", source)
        self.assertIn("evidence.profileId != freshAuthorization.profileId", source)

    def test_approval_does_not_enable_direct_mutation_unlock_or_cleanup(self):
        source = (ROOT / "lib/core/backup/restore_compensation_execution_approval.dart").read_text()
        self.assertIn("bool get canMutateCanonicalFiles => false", source)
        self.assertIn("bool get canUnlockProfile => false", source)
        self.assertIn("bool get canDeleteRecoveryArtifacts => false", source)
        self.assertNotIn("File(", source)
        self.assertNotIn("rename(", source)
        self.assertNotIn("delete(", source)


if __name__ == "__main__":
    unittest.main()
