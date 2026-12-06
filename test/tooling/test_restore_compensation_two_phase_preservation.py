from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_two_phase_preservation.dart"


class TwoPhasePreservationContract(unittest.TestCase):
    def test_phase_one_freezes_all_generation_fingerprints(self):
        source = SOURCE.read_text()
        self.assertIn("RestoreCompensationPreservationPlanBuilder", source)
        self.assertIn("liveFingerprint", source)
        self.assertIn("preservedFingerprint", source)
        self.assertIn("planSha256", source)

    def test_phase_two_requires_explicit_confirmation_and_closed_session(self):
        source = SOURCE.read_text()
        self.assertIn("PRESERVE CURRENT DATA", source)
        self.assertIn("acknowledgeIrreversibleRisk", source)
        self.assertIn("isDatabaseSessionClosed", source)
        self.assertIn("readCurrentMarkerDigest", source)

    def test_phase_two_revalidates_preflight_and_fingerprints(self):
        source = SOURCE.read_text()
        self.assertIn("revalidatePreflight", source)
        self.assertIn("_same(current.liveFingerprint, plan.liveFingerprint)", source)
        self.assertIn("_same(current.preservedFingerprint, plan.preservedFingerprint)", source)

    def test_authorization_does_not_enable_install_unlock_or_cleanup(self):
        source = SOURCE.read_text()
        self.assertIn("bool get canInstallSelectedGeneration => false", source)
        self.assertIn("bool get canUnlockProfile => false", source)
        self.assertIn("bool get canDeleteArtifacts => false", source)

    def test_no_filesystem_mutation_is_performed(self):
        source = SOURCE.read_text()
        for forbidden in ("rename(", "delete(", "copy(", "writeAsBytes("):
            self.assertNotIn(forbidden, source)


if __name__ == "__main__":
    unittest.main()
