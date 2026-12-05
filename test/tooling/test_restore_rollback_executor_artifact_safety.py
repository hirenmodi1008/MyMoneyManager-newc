import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_executor.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_executor_safety_source_test.dart"


class RestoreRollbackExecutorArtifactSafetyTests(unittest.TestCase):
    def test_inputs_are_revalidated_without_following_links(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("followLinks: false", source)
        self.assertIn("_requireRealDirectory(stagingRoot", source)
        self.assertIn("_requireRealDirectory(documentsDirectory", source)
        self.assertIn("Previous-generation database", source)
        self.assertIn("Previous-generation receipt directory", source)
        self.assertIn("Live receipt path must be absent or a real directory", source)

    def test_recovery_outputs_must_not_already_exist(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("for (final output in <FileSystemEntity>[", source)
        self.assertIn("File(currentDbPath)", source)
        self.assertIn("displacedReceipts", source)
        self.assertIn("marker,", source)
        self.assertIn("A recovery output path already exists", source)

    def test_dart_regression_tests_cover_input_and_output_checks(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("rollback revalidates all input artifacts without following links", source)
        self.assertIn("rollback refuses to overwrite pre-existing output artifacts", source)


if __name__ == "__main__":
    unittest.main()
