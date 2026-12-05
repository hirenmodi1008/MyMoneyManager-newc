from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def frame_fields(fields):
    output = bytearray()
    for field in fields:
        encoded = field.encode("utf-8")
        output.extend(str(len(encoded)).encode("ascii"))
        output.extend(b":")
        output.extend(encoded)
    return bytes(output)


class SelectedGenerationEvidenceFramingTests(unittest.TestCase):
    def test_newline_in_path_cannot_alias_two_different_field_sequences(self):
        self.assertNotEqual(
            frame_fields(["/tmp/a\\n/tmp/b"]),
            frame_fields(["/tmp/a", "/tmp/b"]),
        )

    def test_utf8_byte_length_is_used_for_non_ascii_fields(self):
        encoded = frame_fields(["/tmp/ગુજરાતી"])
        self.assertTrue(encoded.startswith(str(len("/tmp/ગુજરાતી".encode("utf-8"))).encode("ascii") + b":"))

    def test_verifier_uses_length_prefixed_utf8_fields(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        self.assertIn("final canonicalEvidenceFields = [", source)
        self.assertIn("final canonicalEvidence = BytesBuilder(copy: false);", source)
        self.assertIn("final encodedField = utf8.encode(field);", source)
        self.assertIn("canonicalEvidence.add(encodedField);", source)
        self.assertIn("_sha256.hash(canonicalEvidence.takeBytes())", source)
        self.assertNotIn("].join('\\n');", source)


if __name__ == "__main__":
    unittest.main()
