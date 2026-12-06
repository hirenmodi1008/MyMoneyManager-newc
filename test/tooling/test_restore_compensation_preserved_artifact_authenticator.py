from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_preserved_artifact_authenticator.dart"


class PreservedArtifactAuthenticatorContract(unittest.TestCase):
    def test_checks_preserved_database_and_bundle_fingerprints(self):
        source = SOURCE.read_text()
        self.assertIn("initialDbDigest != artifacts.databaseSha256", source)
        self.assertIn("initialBundleDigest != artifacts.receiptsBundleSha256", source)
        self.assertIn("finalDbDigest != initialDbDigest", source)
        self.assertIn("finalBundleDigest != initialBundleDigest", source)

    def test_parses_versioned_archive_with_bounds_and_exact_end(self):
        source = SOURCE.read_text()
        self.assertIn("MMMRCPT1", source)
        self.assertIn("_maximumEntries = 10000", source)
        self.assertIn("_maximumTotalBytes", source)
        self.assertIn("Receipt bundle contains trailing bytes", source)
        self.assertIn("ended before an entry was complete", source)

    def test_rejects_path_traversal_and_duplicate_entries(self):
        source = SOURCE.read_text()
        self.assertIn("part == '..'", source)
        self.assertIn("!seen.add(relative)", source)
        self.assertIn("!p.isWithin(root.path, target)", source)
        self.assertIn("followLinks: false", source)

    def test_runs_sqlcipher_and_receipt_authenticator(self):
        source = SOURCE.read_text()
        self.assertIn("_cryptoAuthenticator.authenticate(", source)
        self.assertIn("crypto.fullyAuthenticated", source)
        self.assertIn("authenticatedReceiptCount", source)

    def test_authentication_is_read_only_for_preserved_artifacts(self):
        source = SOURCE.read_text()
        for forbidden in ("rename(", "delete(", "writeAsBytes("):
            self.assertNotIn(forbidden, source)


if __name__ == "__main__":
    unittest.main()
