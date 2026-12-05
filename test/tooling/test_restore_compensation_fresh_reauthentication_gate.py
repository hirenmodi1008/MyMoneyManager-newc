import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AUTH = ROOT / "lib/core/backup/restore_compensation_generation_authenticator.dart"
PLANNER = ROOT / "lib/core/backup/restore_compensation_generation_decision_planner.dart"
GATE = ROOT / "lib/core/backup/restore_compensation_fresh_reauthentication_gate.dart"
DART_TEST = ROOT / "test/core/backup/restore_compensation_fresh_reauthentication_gate_test.dart"


class FreshReauthenticationGateTests(unittest.TestCase):
    def test_journal_sha256_is_bound_to_both_candidate_reports(self):
        source = AUTH.read_text(encoding="utf-8")
        self.assertIn("Sha256().hash(bytes)", source)
        self.assertIn("required this.markerDigest", source)
        self.assertGreaterEqual(source.count("markerDigest: markerDigest"), 4)

    def test_comparison_rejects_different_journal_fingerprints(self):
        source = PLANNER.read_text(encoding="utf-8")
        self.assertIn("live.markerDigest != preserved.markerDigest", source)
        self.assertIn("final String markerDigest", source)

    def test_gate_checks_journal_before_fresh_authentication(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertLess(source.index("_readCurrentMarkerDigest("), source.index("_authenticateCandidates()"))
        self.assertIn("currentDigest != reviewedComparison.markerDigest", source)

    def test_selected_generation_must_pass_fresh_authentication(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertIn("freshComparison.authenticatedChoices.contains(explicitChoice)", source)
        self.assertIn("authorizedForReviewOnly", source)

    def test_gate_never_mutates_or_unlocks(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertIn("bool get canMutate => false", source)
        self.assertIn("bool get canUnlockProfile => false", source)
        self.assertNotIn(".rename(", source)
        self.assertNotIn(".delete(", source)
        self.assertNotIn("restoreEncryptedDatabase(", source)


    def test_gate_fails_closed_when_journal_read_or_authentication_throws(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertIn("on Object", source)
        self.assertIn("could not be re-read safely", source)
        self.assertIn("could not be completed safely", source)
        self.assertIn("RegExp(r'^[0-9a-f]{64}$')", source)

    def test_runtime_tests_cover_gate_exception_and_digest_failures(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("malformed current journal digest blocks", source)
        self.assertIn("journal read exception fails closed", source)
        self.assertIn("fresh authentication exception fails closed", source)


    def test_invalid_reviewed_choice_is_blocked_before_external_reads(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertIn("on StateError", source)
        self.assertIn("not available in the reviewed comparison", source)
        dart_tests = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("choice absent from reviewed comparison blocks", dart_tests)
        self.assertIn("expect(journalReadCalls, 0)", dart_tests)
        self.assertIn("expect(authenticationCalls, 0)", dart_tests)

    def test_unexpected_fresh_comparison_validation_errors_fail_closed(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertIn("Fresh authentication reports could not be validated safely", source)
        self.assertIn("} on Object {", source)


    def test_journal_is_rechecked_after_fresh_authentication(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertIn("_readCurrentMarkerDigest(", source)
        self.assertIn("postAuthenticationDigest", source)
        self.assertIn("changed during fresh authentication", source)
        self.assertLess(
            source.index("_authenticateCandidates()"),
            source.index("postAuthenticationDigest = await _readCurrentMarkerDigest("),
        )

    def test_runtime_tests_cover_journal_change_during_authentication(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("journal change during fresh authentication blocks", source)
        self.assertIn("post-authentication journal read exception fails closed", source)
        self.assertIn("expect(journalReadCalls, 2)", source)

    def test_runtime_tests_cover_stale_and_failed_authentication(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("changed journal invalidates prior review", source)
        self.assertIn("selected generation failing fresh authentication blocks", source)
        self.assertIn("fresh reports bound to another profile are rejected", source)


if __name__ == "__main__":
    unittest.main()
