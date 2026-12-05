from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/profiles/presentation/profile_restore_recovery_screen.dart"


class RecoveryScreenGenerationChoiceUiContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = SCREEN.read_text()

    def test_compensation_journal_has_dedicated_review_action(self):
        self.assertIn("marker.status == RecoveryMarkerStatus.compensationNeedsManualReview", self.source)
        self.assertIn("Authenticate and compare generations", self.source)

    def test_both_generation_candidates_are_authenticated(self):
        self.assertIn("RestoreCompensationGenerationAuthenticator(", self.source)
        self.assertIn("authenticateCandidates(", self.source)
        self.assertIn("RestoreCompensationGenerationDecisionPlanner().compare", self.source)

    def test_explicit_selection_only_offers_authenticated_choices(self):
        self.assertIn("if (candidate.fullyAuthenticated)", self.source)
        self.assertIn("Continue with selection", self.source)
        self.assertIn("choice == null", self.source)

    def test_fresh_reauthentication_happens_before_native_journal_preparation(self):
        self.assertIn("FreshAuthorizedNativeJournalPreparationCoordinator(", self.source)
        self.assertIn("coordinator.authorizeAndPrepare(", self.source)

    def test_profile_keys_are_cleared(self):
        self.assertIn("databaseKey?.fillRange(0, databaseKey.length, 0)", self.source)
        self.assertIn("receiptKey?.fillRange(0, receiptKey.length, 0)", self.source)

    def test_ui_does_not_claim_execution_or_unlock(self):
        self.assertIn("selected-generation installation remains disabled.", self.source)
        self.assertIn("Canonical database and receipt files were not replaced.", self.source)


if __name__ == "__main__":
    unittest.main()
