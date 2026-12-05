from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart"


class SelectedGenerationEvidenceSchemaV2Tests(unittest.TestCase):
    def test_canonical_parent_paths_each_appear_once_in_evidence_fields(self):
        source = SOURCE.read_text()
        start = source.index("final canonicalEvidenceFields = [")
        end = source.index("];", start)
        fields = source[start:end]
        self.assertEqual(len(re.findall(r"canonical\.databaseDirectoryPath,", fields)), 1)
        self.assertEqual(len(re.findall(r"canonical\.receiptDirectoryPath,", fields)), 1)

    def test_schema_marker_is_v2(self):
        source = SOURCE.read_text()
        start = source.index("final canonicalEvidenceFields = [")
        end = source.index("];", start)
        fields = source[start:end]
        self.assertIn("'MyMoneyManager.SelectedGenerationFinalIntegrityEvidence.v2',", fields)
        self.assertNotIn("'MyMoneyManager.SelectedGenerationFinalIntegrityEvidence.v1',", fields)

    def test_no_duplicate_receipt_parent_entry_remains(self):
        source = SOURCE.read_text()
        start = source.index("final canonicalEvidenceFields = [")
        end = source.index("];", start)
        fields = source[start:end]
        self.assertEqual(fields.count("canonical.receiptDirectoryPath,"), 1)


if __name__ == "__main__":
    unittest.main()
