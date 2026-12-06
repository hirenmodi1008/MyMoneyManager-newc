from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class StagingRootCanonicalIsolationTests(unittest.TestCase):
    def test_staging_root_cannot_be_inside_canonical_storage_directories(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        self.assertIn("_isSameOrDescendant(stagingRoot, canonical.databaseDirectoryPath)", source)
        self.assertIn("_isSameOrDescendant(stagingRoot, canonical.receiptDirectoryPath)", source)
        self.assertIn("p.isWithin(normalizedDirectory, normalizedPath)", source)
        self.assertIn("stagingRootOutsideCanonicalDirectories &&", source)

    def test_dart_contract_covers_both_canonical_directories(self):
        source = (ROOT / "test/core/backup/restore_compensation_selected_generation_final_integrity_verifier_test.dart").read_text()
        self.assertIn("keeps staging root outside canonical database and receipt directories", source)


if __name__ == "__main__":
    unittest.main()
