from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()


def method_between(start_marker: str, end_marker: str) -> str:
    start = SOURCE.index(start_marker)
    end = SOURCE.index(end_marker, start)
    return SOURCE[start:end]


class PortableKeyPasswordBufferCleanupTests(unittest.TestCase):
    def test_export_uses_one_password_buffer_for_kdf(self):
        method = method_between("Future<String> exportPortableKeyEnvelope(", "Future<void> importPortableKeyEnvelope(")
        self.assertIn("passwordBytes = utf8.encode(verifiedMasterPassword);", method)
        self.assertIn("secretKey: SecretKey(passwordBytes)", method)

    def test_export_clears_password_buffer_in_finally(self):
        method = method_between("Future<String> exportPortableKeyEnvelope(", "Future<void> importPortableKeyEnvelope(")
        self.assertIn("} finally {", method)
        self.assertIn("passwordBytes?.fillRange(0, passwordBytes.length, 0);", method)

    def test_import_clears_password_buffer_even_on_failure(self):
        method = method_between("Future<List<int>> decryptPortableKeyEnvelope(", "/// Restores a receipt key only when no key exists")
        self.assertIn("secretKey: SecretKey(passwordBytes)", method)
        self.assertIn("finally {\n      passwordBytes.fillRange(0, passwordBytes.length, 0);", method)

    def test_standalone_decrypt_clears_password_buffer_even_on_failure(self):
        method = SOURCE[SOURCE.index("Future<List<int>> decryptPortableReceiptKeyEnvelope("): ]
        self.assertIn("secretKey: SecretKey(passwordBytes)", method)
        self.assertIn("finally {\n    passwordBytes.fillRange(0, passwordBytes.length, 0);", method)

    def test_portable_envelope_format_and_kdf_are_unchanged(self):
        self.assertIn("iterations: 310000", SOURCE)
        self.assertIn("'kdf': 'pbkdf2-hmac-sha256'", SOURCE)
        self.assertIn("'MyMoneyManager/receipt-key-wrap/v1'", SOURCE)


if __name__ == "__main__":
    unittest.main()
