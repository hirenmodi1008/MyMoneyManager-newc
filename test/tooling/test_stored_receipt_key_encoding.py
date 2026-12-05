from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()
START = SOURCE.index("List<int> _decode(String value)")
END = SOURCE.index("Future<List<Map<String, Object?>>> list(", START)
METHOD = SOURCE[START:END]


class StoredReceiptKeyEncodingTests(unittest.TestCase):
    def test_encoded_key_has_exact_length_and_alphabet(self):
        self.assertIn("if (value.length != 43", METHOD)
        self.assertIn("RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(value)", METHOD)

    def test_validation_happens_before_base64_decode(self):
        self.assertLess(METHOD.index("value.length != 43"), METHOD.index("base64Url.decode"))
        self.assertIn("base64Url.decode('$value=')", METHOD)

    def test_decoded_length_is_checked_and_bad_buffer_cleared(self):
        check = METHOD.index("if (bytes.length != 32)")
        clear = METHOD.index("bytes.fillRange(0, bytes.length, 0)", check)
        error = METHOD.index("throw const FormatException", check)
        self.assertLess(check, clear)
        self.assertLess(clear, error)


if __name__ == "__main__":
    unittest.main()
