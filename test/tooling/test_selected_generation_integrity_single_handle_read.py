from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class SelectedGenerationIntegritySingleHandleReadTests(unittest.TestCase):
    def test_hash_and_length_use_one_open_file_handle(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        start = source.index("Future<(int, String)> _fileFacts")
        end = source.index("Future<String> _receiptManifestDigest", start)
        method = source[start:end]
        self.assertIn("file.open(mode: FileMode.read)", method)
        self.assertIn("handle.length()", method)
        self.assertIn("handle.read(64 * 1024)", method)
        self.assertIn("await handle.close()", method)
        self.assertNotIn("file.openRead()", method)
        self.assertNotIn("await file.length()", method)

    def test_dart_contract_covers_single_handle_semantics(self):
        source = (ROOT / "test/core/backup/restore_compensation_selected_generation_final_integrity_verifier_test.dart").read_text()
        self.assertIn("reads file length and content through the same open handle", source)


if __name__ == "__main__":
    unittest.main()
