import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PLANNER = ROOT / "lib/core/backup/restore_compensation_recovery_review.dart"
DART_TEST = ROOT / "test/core/backup/restore_compensation_recovery_review_test.dart"
RECONCILER = ROOT / "lib/core/backup/restore_recovery_marker_reconciler.dart"


class RestoreCompensationRecoveryReviewTests(unittest.TestCase):
    def test_review_only_accepts_compensation_manual_review_status(self):
        source = PLANNER.read_text(encoding="utf-8")
        self.assertIn("RecoveryMarkerStatus.compensationNeedsManualReview", source)
        self.assertIn("A trusted compensation-review candidate is required", source)

    def test_marker_is_revalidated_as_bounded_regular_file(self):
        source = PLANNER.read_text(encoding="utf-8")
        self.assertIn("followLinks: false", source)
        self.assertIn("64 * 1024 + 1", source)
        self.assertIn("markerBytes.length > 64 * 1024", source)
        self.assertIn("FileSystemEntityType.file", source)

    def test_original_journal_path_is_confined_to_staging_root(self):
        source = PLANNER.read_text(encoding="utf-8")
        self.assertIn("restore_commit_${item.profileId.value}.json", source)
        self.assertIn("p.dirname(originalJournalPath)", source)
        self.assertIn("stagingRoot.path", source)
        self.assertIn("p.isAbsolute(rawOriginalJournalPath)", source)

    def test_review_never_authorizes_mutation_or_profile_unlock(self):
        source = PLANNER.read_text(encoding="utf-8")
        self.assertIn("bool get canMutate => false", source)
        self.assertIn("bool get canUnlockProfile => false", source)
        self.assertIn("requiresFreshCryptographicAuthentication => true", source)

    def test_dart_runtime_test_covers_present_missing_and_invalid_candidate(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("reports current artifact states without authorizing mutation", source)
        self.assertIn("reports missing live database", source)
        self.assertIn("rejects candidate with a different marker status", source)


if __name__ == "__main__":
    unittest.main()
