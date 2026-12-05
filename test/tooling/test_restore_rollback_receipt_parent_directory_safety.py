import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_crypto_authenticator.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_crypto_authenticator_filesystem_safety_source_test.dart"


class RestoreRollbackReceiptParentDirectorySafetyTests(unittest.TestCase):
    def test_each_receipt_path_component_is_checked_without_following_links(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("_requireReceiptPathHasRealDirectories(", source)
        self.assertIn("relativePath.split(p.separator)", source)
        self.assertIn("followLinks: false", source)
        self.assertIn("FileSystemEntityType.directory", source)
        self.assertIn("missing, linked, or non-directory parent", source)

    def test_dart_source_contract_test_covers_parent_components(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("every receipt path parent component is checked without following links", source)


if __name__ == "__main__":
    unittest.main()
