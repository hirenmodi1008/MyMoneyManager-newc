from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SERVICE = (ROOT / 'lib/core/profiles/cross_device_profile_restore_preflight_service.dart').read_text()
REGISTRY = (ROOT / 'lib/core/profiles/profile_registry_snapshot_installation_service.dart').read_text()
RECEIPTS = (ROOT / 'lib/features/finance/data/encrypted_attachment_service.dart').read_text()
DART_TEST = (ROOT / 'test/core/profiles/cross_device_profile_restore_preflight_source_test.dart').read_text()


class CrossDeviceProfileRestorePreflightTests(unittest.TestCase):
    def test_registry_snapshot_is_verified_before_key_envelopes(self):
        registry = SERVICE.index('await _registryInstaller.verifyOnNewDevice(')
        db_presence = SERVICE.index('await _databaseKeyEnvelopes.contains(profileId)')
        receipt_presence = SERVICE.index('await _receiptKeyService.hasValidStoredKey()')
        db_decrypt = SERVICE.index('unwrapPortableDatabaseKeyEnvelope(')
        receipt_decrypt = SERVICE.index('decryptPortableKeyEnvelope(')
        self.assertLess(registry, db_presence)
        self.assertLess(db_presence, receipt_presence)
        self.assertLess(receipt_presence, db_decrypt)
        self.assertLess(db_decrypt, receipt_decrypt)

    def test_preflight_clears_both_returned_key_buffers(self):
        self.assertIn('databaseKey.fillRange(0, databaseKey.length, 0);', SERVICE)
        self.assertIn('receiptKey.fillRange(0, receiptKey.length, 0);', SERVICE)
        self.assertIn('} finally {', SERVICE)

    def test_receipt_decrypt_is_read_only_and_returns_a_copy(self):
        start = RECEIPTS.index('Future<List<int>> decryptPortableKeyEnvelope(')
        end = RECEIPTS.index('/// Restores a receipt key only when no key exists', start)
        method = RECEIPTS[start:end]
        self.assertIn('return List<int>.from(clear);', method)
        self.assertNotIn('_storage.write(', method)
        self.assertIn('clear?.fillRange(0, clear.length, 0);', method)

    def test_registry_verification_is_read_only_and_used_by_install(self):
        self.assertIn('Future<void> verifyOnNewDevice({', REGISTRY)
        self.assertIn('await verifyOnNewDevice(', REGISTRY)
        self.assertIn('recoveredRegistryKey.fillRange(0, recoveredRegistryKey.length, 0);', REGISTRY)

    def test_dart_source_contract_test_covers_no_write_preflight(self):
        self.assertIn('does not persist', DART_TEST)
        self.assertIn('decryptPortableKeyEnvelope', DART_TEST)
        self.assertIn('verifyOnNewDevice', DART_TEST)


if __name__ == '__main__':
    unittest.main()
