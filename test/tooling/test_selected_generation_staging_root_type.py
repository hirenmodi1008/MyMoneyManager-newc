from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class SelectedGenerationStagingRootTypeTests(unittest.TestCase):
    def test_staging_root_must_be_a_real_directory_without_following_links(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        start = source.index("final stagingRoot =")
        end = source.index("final allVerified =", start)
        block = source[start:end]
        self.assertIn("FileSystemEntity.type(stagingRoot, followLinks: false)", block)
        self.assertIn("FileSystemEntityType.directory", block)
        self.assertIn("stagingRootIsDirectory &&", block)

    def test_dart_contract_covers_staging_root_type_check(self):
        source = (ROOT / "test/core/backup/restore_compensation_selected_generation_final_integrity_verifier_test.dart").read_text()
        self.assertIn("requires a real non-symlink staging directory before isolation passes", source)


if __name__ == "__main__":
    unittest.main()
