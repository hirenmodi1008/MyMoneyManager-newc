from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_selected_generation_installation_gate.dart"


class SelectedGenerationInstallationGateContract(unittest.TestCase):
    def test_requires_preservation_readiness_bound_to_same_plan(self):
        source = SOURCE.read_text()
        self.assertIn("PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated", source)
        self.assertIn("report.planSha256 == plan.planSha256", source)
        self.assertIn("report.journalSnapshotCount == 5", source)

    def test_requires_selected_generation_to_match_explicit_choice(self):
        source = SOURCE.read_text()
        self.assertIn("_matchesChoice(plan, selectedGeneration)", source)
        self.assertIn("CompensationGenerationKind.liveGeneration", source)
        self.assertIn("CompensationGenerationKind.preservedCurrentGeneration", source)
        self.assertIn("candidate.profileId == plan.profileId", source)
        self.assertIn("candidate.markerDigest == plan.markerDigest", source)

    def test_requires_fresh_authentication_and_exact_fingerprint(self):
        source = SOURCE.read_text()
        self.assertIn("revalidateSelectedGeneration", source)
        self.assertIn("_sameFingerprint", source)
        self.assertIn("fullyAuthenticated", source)
        self.assertIn("_matchesAuthenticationPath", source)

    def test_requires_closed_session_and_typed_phrase(self):
        source = SOURCE.read_text()
        self.assertIn("isDatabaseSessionClosed", source)
        self.assertIn("INSTALL SELECTED GENERATION", source)
        self.assertIn("acknowledgeIrreversibleRisk", source)

    def test_never_grants_mutation_unlock_rollback_or_cleanup(self):
        source = SOURCE.read_text()
        self.assertIn("canInstallSelectedGeneration => false", source)
        self.assertIn("canMutateCanonicalFiles => false", source)
        self.assertIn("canRollbackAutomatically => false", source)
        self.assertIn("canUnlockProfile => false", source)
        self.assertIn("canDeleteArtifacts => false", source)

    def test_gate_does_not_perform_filesystem_mutations(self):
        source = SOURCE.read_text()
        for forbidden in ("rename(", "delete(", "writeAsBytes(", "promoteStagedFileNoReplace"):
            self.assertNotIn(forbidden, source)


if __name__ == "__main__":
    unittest.main()
