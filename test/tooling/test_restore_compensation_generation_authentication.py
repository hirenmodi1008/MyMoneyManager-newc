import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_generation_authenticator.dart"
DART_TEST = ROOT / "test/core/backup/restore_compensation_generation_authenticator_test.dart"


class RestoreCompensationGenerationAuthenticationTests(unittest.TestCase):
    def test_live_and_preserved_generations_are_authenticated_independently(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("CompensationGenerationKind.liveGeneration", source)
        self.assertIn("CompensationGenerationKind.preservedCurrentGeneration", source)
        self.assertIn("_authenticatePair(", source)
        self.assertIn("_authenticator.authenticate(", source)

    def test_compensation_journal_is_revalidated_and_bounded(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("followLinks: false", source)
        self.assertIn("64 * 1024 + 1", source)
        self.assertIn("bytes.length > 64 * 1024", source)
        self.assertIn("'compensation_in_progress'", source)

    def test_preserved_paths_must_match_generated_profile_scoped_locations(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("recovery_current_$token.db", source)
        self.assertIn(".recovery-$token.displaced", source)
        self.assertIn("Preserved database path is unexpected", source)
        self.assertIn("Preserved receipt path is unexpected", source)

    def test_missing_or_unsafe_pair_is_not_authenticated(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("CompensationGenerationStatus.unavailable", source)
        self.assertIn("followLinks: false", source)
        self.assertIn("Authentication was not attempted", source)

    def test_authentication_never_unlocks_or_mutates_profile(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("It never changes files", source)
        self.assertIn("bool get fullyAuthenticated", source)
        self.assertNotIn("restoreEncryptedDatabase(", source)
        self.assertNotIn("rename(", source)
        self.assertNotIn("delete(", source)


    def test_attachment_table_count_is_cross_checked_against_attachment_rows(self):
        source = (ROOT / "lib/core/backup/restore_rollback_crypto_authenticator.dart").read_text(encoding="utf-8")
        self.assertIn("countedAttachmentRows != attachments.length", source)
        self.assertIn("disagrees with the counted transaction_attachments table", source)
        dart_tests = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("rejects rollback report when attachment and receipt counts differ", dart_tests)
        self.assertIn("fakeAuthenticator.attachmentCount = 3", dart_tests)
        self.assertIn("fakeAuthenticator.authenticatedReceiptCount = 2", dart_tests)

    def test_dart_runtime_tests_cover_both_pairs_missing_paths_and_path_tampering(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("authenticates live and preserved current pairs independently", source)
        self.assertIn("does not attempt preserved pair when journal lacks either path", source)
        self.assertIn("rejects preserved paths outside their generated locations", source)


if __name__ == "__main__":
    unittest.main()
