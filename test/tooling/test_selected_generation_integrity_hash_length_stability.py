from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class SelectedGenerationIntegrityHashLengthStabilityTests(unittest.TestCase):
    def test_file_hashing_checks_streamed_and_post_read_lengths(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        self.assertIn("var bytesRead = 0;", source)
        self.assertIn("bytesRead += chunk.length;", source)
        self.assertIn("if (bytesRead != length || lengthAfterRead != length)", source)
        self.assertIn("Integrity input changed size while being hashed.", source)

    def test_dart_contract_covers_length_stability(self):
        source = (ROOT / "test/core/backup/restore_compensation_selected_generation_final_integrity_verifier_test.dart").read_text()
        self.assertIn("checks byte count and file length stability while hashing", source)


if __name__ == "__main__":
    unittest.main()
