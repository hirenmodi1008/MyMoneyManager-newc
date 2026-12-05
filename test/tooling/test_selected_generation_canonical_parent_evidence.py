from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class SelectedGenerationCanonicalParentEvidenceTests(unittest.TestCase):
    def test_both_canonical_parent_directories_are_digest_fields(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        start = source.index("final canonicalEvidenceFields = [")
        end = source.index("];", start) + 2
        fields = source[start:end]
        self.assertIn("canonical.databaseDirectoryPath,", fields)
        self.assertIn("canonical.receiptDirectoryPath,", fields)

    def test_parent_paths_are_the_same_values_used_by_isolation_gate(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        self.assertIn("_isSameOrDescendant(stagingRoot, canonical.databaseDirectoryPath)", source)
        self.assertIn("_isSameOrDescendant(stagingRoot, canonical.receiptDirectoryPath)", source)

    def test_dart_contract_covers_canonical_parent_evidence(self):
        source = (ROOT / "test/core/backup/restore_compensation_selected_generation_final_integrity_verifier_test.dart").read_text()
        self.assertIn("binds canonical parent directories used by staging isolation into evidence", source)


if __name__ == "__main__":
    unittest.main()
