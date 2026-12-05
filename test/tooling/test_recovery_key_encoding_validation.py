from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()
START = SOURCE.index("List<int> _decodeRecoveryKey(String value)")
END = SOURCE.index("Future<void> add(", START)
METHOD = SOURCE[START:END]


class RecoveryKeyEncodingValidationTests(unittest.TestCase):
    def test_exact_length_and_base64url_alphabet(self):
        self.assertIn("normalized.length != 43", METHOD)
        self.assertIn("RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(normalized)", METHOD)

    def test_format_is_checked_before_decoding(self):
        self.assertLess(METHOD.index("normalized.length != 43"), METHOD.index("base64Url.decode"))

    def test_wrong_decoded_length_clears_buffer_before_error(self):
        check = METHOD.index("if (decoded.length != 32)")
        clear = METHOD.index("decoded.fillRange(0, decoded.length, 0)", check)
        error = METHOD.index("throw const FormatException", check)
        self.assertLess(check, clear)
        self.assertLess(clear, error)

    def test_valid_decoded_key_is_returned(self):
        self.assertIn("return decoded;", METHOD)


if __name__ == "__main__":
    unittest.main()
