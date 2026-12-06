from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart"


class CanonicalDatabaseDirectoryReportTests(unittest.TestCase):
    def test_report_declares_canonical_database_directory(self):
        source = SOURCE.read_text()
        self.assertIn("required this.canonicalDatabaseDirectoryPath,", source)
        self.assertIn("final String canonicalDatabaseDirectoryPath;", source)

    def test_report_constructor_receives_resolved_canonical_parent(self):
        source = SOURCE.read_text()
        self.assertIn("canonicalDatabaseDirectoryPath: canonical.databaseDirectoryPath,", source)

    def test_evidence_and_report_use_same_canonical_parent_value(self):
        source = SOURCE.read_text()
        self.assertIn("canonical.databaseDirectoryPath,", source)
        self.assertIn("canonicalDatabaseDirectoryPath: canonical.databaseDirectoryPath,", source)

    def test_report_remains_non_authorizing(self):
        source = SOURCE.read_text()
        self.assertIn("bool get canInstall => false;", source)
        self.assertIn("bool get canReplaceCanonicalFiles => false;", source)
        self.assertIn("bool get canRollback => false;", source)


if __name__ == "__main__":
    unittest.main()
