import '../security/registry_recovery_manager.dart';
import 'encrypted_file_profile_registry_store.dart';

/// Coordinates first-time installation of a profile-scoped encrypted registry
/// snapshot on a clean device.
///
/// The recovery envelope authenticates and installs the registry key first.
/// The encrypted profile snapshot is then authenticated and installed using
/// that recovered key. Existing local registry state is never overwritten.
class ProfileRegistrySnapshotInstallationService {
  ProfileRegistrySnapshotInstallationService({
    required RegistryRecoveryManager recoveryManager,
    required EncryptedFileProfileRegistryStore registryStore,
  })  : _recoveryManager = recoveryManager,
        _registryStore = registryStore;

  final RegistryRecoveryManager _recoveryManager;
  final EncryptedFileProfileRegistryStore _registryStore;

  /// Performs read-only authentication of the recovery envelope and registry
  /// snapshot. No key or registry file is persisted by this method.
  Future<void> verifyOnNewDevice({
    required List<int> recoveryEnvelopeBytes,
    required String recoveryKey,
    required List<int> encryptedProfileSnapshot,
    required String expectedProfileId,
  }) async {
    if (expectedProfileId.trim().isEmpty) {
      throw ArgumentError.value(
        expectedProfileId,
        'expectedProfileId',
        'Profile ID is required.',
      );
    }
    if (encryptedProfileSnapshot.isEmpty) {
      throw ArgumentError('Encrypted profile snapshot is required.');
    }

    await _recoveryManager.assertNewDeviceInstallTargetIsEmpty();
    if (await _registryStore.hasEncryptedSnapshot()) {
      throw StateError(
        'A profile registry already exists. Refusing cross-device snapshot installation.',
      );
    }

    final recoveredRegistryKey =
        await _recoveryManager.decryptRecoveryEnvelope(
      envelopeBytes: recoveryEnvelopeBytes,
      recoveryKey: recoveryKey,
    );
    try {
      await _registryStore.verifyProfileEncryptedSnapshotWithKey(
        encryptedProfileSnapshot,
        registryKeyBytes: recoveredRegistryKey,
        expectedProfileId: expectedProfileId,
      );
    } finally {
      recoveredRegistryKey.fillRange(0, recoveredRegistryKey.length, 0);
    }
  }

  Future<void> installOnNewDevice({
    required List<int> recoveryEnvelopeBytes,
    required String recoveryKey,
    required List<int> encryptedProfileSnapshot,
    required String expectedProfileId,
  }) async {
    // Keep the read-only verification as the first step so invalid recovery
    // material cannot leave newly persisted destination key material behind.
    await verifyOnNewDevice(
      recoveryEnvelopeBytes: recoveryEnvelopeBytes,
      recoveryKey: recoveryKey,
      encryptedProfileSnapshot: encryptedProfileSnapshot,
      expectedProfileId: expectedProfileId,
    );

    await _recoveryManager.installAndRecoverOnNewDevice(
      envelopeBytes: recoveryEnvelopeBytes,
      recoveryKey: recoveryKey,
    );
    await _registryStore.importEncryptedSnapshot(encryptedProfileSnapshot);

    final installed = await _registryStore.readAll();
    if (installed.length != 1 || installed.single.id != expectedProfileId) {
      throw StateError(
        'Installed profile registry does not match the requested profile.',
      );
    }
  }
}
