from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()


class ReceiptMasterPasswordBoundTests(unittest.TestCase):
    def test_shared_password_limit_is_defined(self):
        self.assertIn('void _requireBoundedMasterPassword(String password)', SOURCE)
        self.assertIn('password.length > 1024', SOURCE)
        self.assertIn('up to 4,096 UTF-8 bytes', SOURCE)

    def test_export_checks_before_pbkdf2(self):
        start = SOURCE.index('Future<String> exportPortableKeyEnvelope(')
        guard = SOURCE.index('_requireBoundedMasterPassword(verifiedMasterPassword)', start)
        kdf = SOURCE.index('pbkdf2.deriveKey(', start)
        self.assertLess(guard, kdf)

    def test_import_checks_before_pbkdf2(self):
        start = SOURCE.index('Future<List<int>> decryptPortableKeyEnvelope(')
        guard = SOURCE.index('_requireBoundedMasterPassword(verifiedMasterPassword)', start)
        kdf = SOURCE.index('Pbkdf2(', start)
        self.assertLess(guard, kdf)

    def test_standalone_decrypt_checks_before_pbkdf2(self):
        start = SOURCE.index('Future<List<int>> decryptPortableReceiptKeyEnvelope(')
        guard = SOURCE.index('_requireBoundedMasterPassword(masterPassword)', start)
        kdf = SOURCE.index('Pbkdf2(', start)
        self.assertLess(guard, kdf)


if __name__ == '__main__':
    unittest.main()
