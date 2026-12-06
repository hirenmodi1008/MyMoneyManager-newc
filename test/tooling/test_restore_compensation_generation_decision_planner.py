import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_generation_decision_planner.dart"
DART_TEST = ROOT / "test/core/backup/restore_compensation_generation_decision_planner_test.dart"


class RestoreCompensationGenerationDecisionPlannerTests(unittest.TestCase):
    def test_only_authenticated_candidates_are_offered(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("if (live.fullyAuthenticated)", source)
        self.assertIn("if (preserved.fullyAuthenticated)", source)
        self.assertIn("authenticatedChoices", source)

    def test_count_differences_are_informational_not_a_winner_rule(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("informational only", source)
        self.assertIn("proof of corruption", source)
        self.assertNotIn("sort(", source)

    def test_no_candidate_blocks_and_no_auto_selection_occurs(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("CompensationRecoveryDecisionStatus.blocked", source)
        self.assertIn("not automatically selected or restored", source)
        self.assertIn("validateExplicitChoice", source)

    def test_planner_cannot_execute_or_unlock(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("bool get canExecuteRecovery => false", source)
        self.assertIn("bool get canUnlockProfile => false", source)
        self.assertNotIn("rename(", source)
        self.assertNotIn("delete(", source)
        self.assertNotIn("restoreEncryptedDatabase(", source)

    def test_runtime_tests_cover_two_one_zero_and_duplicate_candidates(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("both authenticated candidates require an explicit choice", source)
        self.assertIn("one authenticated candidate is eligible but never auto-selected", source)
        self.assertIn("no authenticated candidates blocks recovery", source)
        self.assertIn("duplicate generation reports are rejected", source)


    def test_runtime_tests_cover_negative_table_count_rejection(self):
        source = DART_TEST.read_text(encoding="utf-8")
        scenario = source.split("test('negative table counts", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("'money_transactions': -1", scenario)
        self.assertIn("throwsArgumentError", scenario)

    def test_runtime_tests_cover_empty_journal_digest_rejection(self):
        source = DART_TEST.read_text(encoding="utf-8")
        scenario = source.split("test('empty journal digest", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("markerDigest: ''", scenario)
        self.assertIn("throwsArgumentError", scenario)



    def test_authenticated_reports_require_complete_matching_nonnegative_receipt_counts(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("candidate.attachmentCount != null", source)
        self.assertIn("candidate.authenticatedReceiptCount != null", source)
        self.assertIn("candidate.authenticatedReceiptCount == candidate.attachmentCount", source)
        self.assertIn("candidate.attachmentCount! >= 0", source)
        dart_tests = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("authenticated report with missing attachment counts is rejected", dart_tests)
        self.assertIn("authenticated report with negative attachment count is rejected", dart_tests)
        self.assertIn("authenticated receipt count must match attachment count", dart_tests)

    def test_planner_requires_canonical_sha256_journal_digest(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn(r"RegExp(r'^[0-9a-f]{64}$')", source)
        self.assertIn("canonical SHA-256 compensation journal fingerprint", source)

    def test_runtime_tests_cover_short_journal_digest_rejection(self):
        source = DART_TEST.read_text(encoding="utf-8")
        scenario = source.split("test('short journal digest", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("markerDigest: 'a' * 63", scenario)
        self.assertIn("throwsArgumentError", scenario)

    def test_runtime_tests_cover_non_hexadecimal_journal_digest_rejection(self):
        source = DART_TEST.read_text(encoding="utf-8")
        scenario = source.split("test('non-hexadecimal journal digest", 1)[1].split("\\n  });", 1)[0]
        self.assertIn("markerDigest: '${'a' * 63}g'", scenario)
        self.assertIn("throwsArgumentError", scenario)


if __name__ == "__main__":
    unittest.main()
