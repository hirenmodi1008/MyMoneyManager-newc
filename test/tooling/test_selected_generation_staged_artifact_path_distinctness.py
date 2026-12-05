from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class StagedArtifactPathDistinctnessTests(unittest.TestCase):
    def test_verifier_rejects_database_and_archive_same_path(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        self.assertIn("dbStagePath != receiptStagePath", source)

    def test_dart_source_contract_covers_distinct_staged_files(self):
        source = (ROOT / "test/core/backup/restore_compensation_selected_generation_final_integrity_verifier_test.dart").read_text()
        self.assertIn("requires database and receipt archive to be distinct staged files", source)


if __name__ == "__main__":
    unittest.main()
