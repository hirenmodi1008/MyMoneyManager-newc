from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]


class FreshAuthorizedJournalCoordinatorContract(unittest.TestCase):
    def test_coordinator_runs_fresh_gate_before_preparation(self):
        source = (ROOT / "lib/core/backup/restore_compensation_native_journal_preparation.dart").read_text()
        coordinator = source.split("class FreshAuthorizedNativeJournalPreparationCoordinator", 1)[1]
        gate_call = coordinator.index("_reauthenticationGate.authorize")
        blocked_check = coordinator.index("FreshRecoveryAuthorizationStatus.authorizedForReviewOnly")
        prepare_call = coordinator.index("_preparationService.prepare")
        self.assertLess(gate_call, blocked_check)
        self.assertLess(blocked_check, prepare_call)

    def test_explicit_choice_and_authenticated_candidate_are_required(self):
        source = (ROOT / "lib/core/backup/restore_compensation_native_journal_preparation.dart").read_text()
        self.assertIn("authorization.choice != explicitChoice", source)
        self.assertIn("!authorization.selectedGeneration!.fullyAuthenticated", source)

    def test_blocked_authorization_does_not_create_journal(self):
        source = (ROOT / "lib/core/backup/restore_compensation_native_journal_preparation.dart").read_text()
        self.assertIn("No transaction journal was created.", source)
        self.assertIn("return _preparationService.prepare(", source)

    def test_preparation_remains_journal_only(self):
        source = (ROOT / "lib/core/backup/restore_compensation_native_journal_preparation.dart").read_text()
        self.assertIn("It never invokes transaction steps", source)
        self.assertIn("changes canonical", source)


    def test_dart_coordinator_tests_cover_unreviewed_choice_short_circuit(self):
        source = (ROOT / "test/core/backup/restore_compensation_native_journal_preparation_coordinator_test.dart").read_text()
        self.assertRegex(
            source,
            r"test\(\s*'unreviewed choice is rejected before marker read or candidate authentication'",
        )
        self.assertIn("authenticationFailed", source)
        self.assertIn("expect(markerReads, 0)", source)
        self.assertIn("expect(authenticationCalls, 0)", source)

    def test_dart_coordinator_tests_cover_fresh_selected_candidate_failure(self):
        source = (ROOT / "test/core/backup/restore_compensation_native_journal_preparation_coordinator_test.dart").read_text()
        self.assertIn("freshly unauthenticated selected candidate blocks journal preparation", source)
        self.assertIn("expect(authenticationCalls, 1)", source)
        self.assertIn("throwsStateError", source)

    def test_dart_coordinator_tests_prevent_fallback_to_other_authenticated_candidate(self):
        source = (ROOT / "test/core/backup/restore_compensation_native_journal_preparation_coordinator_test.dart").read_text()
        self.assertRegex(
            source,
            r"test\(\s*'fresh selected candidate is not substituted with another valid candidate'",
        )
        self.assertIn("CompensationRecoveryGenerationChoice.liveGeneration", source)
        self.assertIn("CompensationGenerationKind.preservedCurrentGeneration", source)
        self.assertIn("authenticationFailed", source)
        self.assertIn("throwsStateError", source)


    def test_dart_coordinator_tests_cover_marker_read_exception_short_circuit(self):
        source = (ROOT / "test/core/backup/restore_compensation_native_journal_preparation_coordinator_test.dart").read_text()
        scenario = source.split("test('marker read failure aborts", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("throw StateError('marker read failed')", scenario)
        self.assertIn("expect(markerReads, 1)", scenario)
        self.assertIn("expect(authenticationCalls, 0)", scenario)

    def test_dart_coordinator_tests_cover_authentication_callback_exception(self):
        source = (ROOT / "test/core/backup/restore_compensation_native_journal_preparation_coordinator_test.dart").read_text()
        scenario = source.split("test('candidate authentication exception aborts", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("throw StateError('candidate authentication failed')", scenario)
        self.assertIn("expect(authenticationCalls, 1)", scenario)
        self.assertIn("throwsStateError", scenario)

    def test_dart_coordinator_tests_cover_choice_absent_from_reviewed_comparison(self):
        source = (ROOT / "test/core/backup/restore_compensation_native_journal_preparation_coordinator_test.dart").read_text()
        scenario = source.split("test('choice absent from reviewed comparison", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("CompensationRecoveryGenerationChoice.liveGeneration", scenario)
        self.assertIn("expect(markerReads, 0)", scenario)
        self.assertIn("expect(authenticationCalls, 0)", scenario)


    def test_fresh_gate_dart_tests_cover_duplicate_generation_reports(self):
        source = (ROOT / "test/core/backup/restore_compensation_fresh_reauthentication_gate_test.dart").read_text()
        scenario = source.split("test('duplicate fresh generation reports", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("CompensationGenerationKind.liveGeneration", scenario)
        self.assertIn("FreshRecoveryAuthorizationStatus.blocked", scenario)
        self.assertIn("selectedGeneration, isNull", scenario)

    def test_fresh_gate_dart_tests_cover_missing_generation_report(self):
        source = (ROOT / "test/core/backup/restore_compensation_fresh_reauthentication_gate_test.dart").read_text()
        scenario = source.split("test('incomplete fresh generation pair", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("authenticateCandidates: () async => [", scenario)
        self.assertIn("FreshRecoveryAuthorizationStatus.blocked", scenario)
        self.assertIn("result.choice, isNull", scenario)

    def test_fresh_gate_dart_tests_cover_inconsistent_marker_digests(self):
        source = (ROOT / "test/core/backup/restore_compensation_fresh_reauthentication_gate_test.dart").read_text()
        scenario = source.split("test('fresh generation reports with different journal digests", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("markerDigest: 'b' * 64", scenario)
        self.assertIn("FreshRecoveryAuthorizationStatus.blocked", scenario)


if __name__ == "__main__":
    unittest.main()
