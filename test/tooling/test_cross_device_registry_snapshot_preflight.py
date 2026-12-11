from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
RECOVERY = (ROOT / 'lib/core/security/registry_recovery_manager.dart').read_text()
REGISTRY = (ROOT / 'lib/core/profiles/encrypted_file_profile_registry_store.dart').read_text()
INSTALLER = (ROOT / 'lib/core/profiles/profile_registry_snapshot_installation_service.dart').read_text()
DART_TEST = (ROOT / 'test/core/profile_registry_snapshot_installation_service_test.dart').read_text()


class CrossDeviceRegistrySnapshotPreflightTests(unittest.TestCase):
    def test_recovery_key_can_be_authenticated_without_persisting_it(self):
        self.assertIn('Future<List<int>> decryptRecoveryEnvelope({', RECOVERY)
        self.assertIn('assertNewDeviceInstallTargetIsEmpty()', RECOVERY)
        self.assertIn('recoveryBytes.fillRange(0, recoveryBytes.length, 0);', RECOVERY)
        self.assertIn('Future<void> recoverWithKey(String recoveryKey) async {', RECOVERY)

    def test_snapshot_can_be_verified_with_transient_recovered_key(self):
        self.assertIn('Future<void> verifyProfileEncryptedSnapshotWithKey(', REGISTRY)
        self.assertIn('Future<bool> hasEncryptedSnapshot()', REGISTRY)
        self.assertIn('keyBytesOverride: registryKeyBytes,', REGISTRY)
        self.assertIn('profiles.single.id != expectedProfileId', REGISTRY)

    def test_snapshot_preflight_precedes_destination_persistence(self):
        preflight = INSTALLER.index('verifyProfileEncryptedSnapshotWithKey(')
        persist = INSTALLER.index('installOrResumeOnNewDevice(')
        import_snapshot = INSTALLER.index('importEncryptedSnapshot(')
        self.assertIn('verifyOnNewDevice(', INSTALLER)
        self.assertIn('verifyInstallOrResumeOnNewDevice(', RECOVERY)
        self.assertLess(preflight, persist)
        self.assertLess(persist, import_snapshot)
        self.assertIn('recoveredRegistryKey.fillRange(0, recoveredRegistryKey.length, 0);', INSTALLER)

    def test_profile_mismatch_test_requires_clean_destination(self):
        self.assertIn('expect(await destinationKeys.hasStoredKey(), isFalse);', DART_TEST)
        self.assertIn('profile_registry.recovery', DART_TEST)
        self.assertIn('existing registry snapshot blocks installation', DART_TEST)


if __name__ == '__main__':
    unittest.main()
