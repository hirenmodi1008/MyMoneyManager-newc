from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def encode_counted_fields(fields):
    output = bytearray()
    count = str(len(fields)).encode("ascii")
    output.extend(str(len(count)).encode("ascii") + b":" + count)
    for field in fields:
        encoded = field.encode("utf-8")
        output.extend(str(len(encoded)).encode("ascii") + b":" + encoded)
    return bytes(output)


class SelectedGenerationEvidenceFieldCountTests(unittest.TestCase):
    def test_field_count_prefix_distinguishes_different_field_sequences(self):
        self.assertNotEqual(
            encode_counted_fields(["alpha", "beta"]),
            encode_counted_fields(["alpha", "beta", ""]),
        )

    def test_zero_and_multi_field_counts_are_encoded_as_byte_lengths(self):
        self.assertTrue(encode_counted_fields([]).startswith(b"1:0"))
        self.assertTrue(encode_counted_fields(["a", "b"]).startswith(b"1:2"))

    def test_verifier_emits_field_count_before_field_payloads(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        count_match = re.search(
            r"final fieldCountBytes\s*=\s*utf8\.encode\(canonicalEvidenceFields\.length\.toString\(\)\);",
            source,
        )
        self.assertIsNotNone(count_match)
        loop_at = source.index("for (final field in canonicalEvidenceFields)", count_match.end())
        self.assertLess(count_match.start(), loop_at)
        self.assertIn("canonicalEvidence.add(fieldCountBytes);", source)

    def test_dart_source_contract_covers_field_count_prefix(self):
        source = (ROOT / "test/core/backup/restore_compensation_selected_generation_final_integrity_verifier_test.dart").read_text()
        self.assertIn("prefixes the evidence stream with an explicit field count", source)


if __name__ == "__main__":
    unittest.main()
