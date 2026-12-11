import '../security/registry_recovery_manager.dart';
import 'encrypted_file_profile_registry_store.dart';

/// Coordinates crash-resumable installation of a profile-scoped encrypted
/// registry snapshot on a new device. Partial key/envelope installation is
/// accepted only when it matches the authenticated incoming backup exactly.
class ProfileRegistrySnapshotInstallationService {
  ProfileRegistrySnapshotInstallationService({
    required RegistryRecoveryManager recoveryManager,
    required EncryptedFileProfileRegistryStore registryStore,
  })  : _recoveryManager = recoveryManager,
        _registryStore = registryStore;

  final RegistryRecoveryManager _recoveryManager;
  final EncryptedFileProfileRegistryStore _registryStore;

  /// Authenticates the recovery material and snapshot without persisting keys
  /// or files. Matching partial installation state is allowed for safe retry;
  /// unrelated existing state is never overwritten.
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

    await _recoveryManager.verifyInstallOrResumeOnNewDevice(
      envelopeBytes: recoveryEnvelopeBytes,
      recoveryKey: recoveryKey,
    );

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

    if (await _registryStore.hasEncryptedSnapshot()) {
      if (!await _registryStore
          .isEncryptedSnapshotIdentical(encryptedProfileSnapshot)) {
        throw StateError(
          'A different profile registry already exists. Refusing snapshot overwrite.',
        );
      }
      await _registryStore.verifyProfileEncryptedSnapshot(
        encryptedProfileSnapshot,
        expectedProfileId: expectedProfileId,
      );
    }
  }

  /// Completes a first install or resumes one interrupted after recovery
  /// envelope persistence, secure-key persistence, or registry-file promotion.
  Future<void> installOnNewDevice({
    required List<int> recoveryEnvelopeBytes,
    required String recoveryKey,
    required List<int> encryptedProfileSnapshot,
    required String expectedProfileId,
  }) async {
    await _registryStore.withSnapshotInstallationLock(() async {
      await _installOnNewDeviceLocked(
        recoveryEnvelopeBytes: recoveryEnvelopeBytes,
        recoveryKey: recoveryKey,
        encryptedProfileSnapshot: encryptedProfileSnapshot,
        expectedProfileId: expectedProfileId,
      );
    });
  }

  Future<void> _installOnNewDeviceLocked({
    required List<int> recoveryEnvelopeBytes,
    required String recoveryKey,
    required List<int> encryptedProfileSnapshot,
    required String expectedProfileId,
  }) async {
    await verifyOnNewDevice(
      recoveryEnvelopeBytes: recoveryEnvelopeBytes,
      recoveryKey: recoveryKey,
      encryptedProfileSnapshot: encryptedProfileSnapshot,
      expectedProfileId: expectedProfileId,
    );

    if (await _registryStore.hasEncryptedSnapshot()) {
      // verifyOnNewDevice has already proved this is the exact requested
      // snapshot and that it decrypts to the expected single profile.
      return;
    }

    await _recoveryManager.installOrResumeOnNewDevice(
      envelopeBytes: recoveryEnvelopeBytes,
      recoveryKey: recoveryKey,
    );

    try {
      await _registryStore.importEncryptedSnapshot(encryptedProfileSnapshot);
    } catch (_) {
      // Another concurrent installer may have promoted the same snapshot.
      // Accept only an exact byte match; never hide a real write failure.
      if (!await _registryStore
          .isEncryptedSnapshotIdentical(encryptedProfileSnapshot)) {
        rethrow;
      }
    }

    final installed = await _registryStore.readAll();
    if (installed.length != 1 || installed.single.id != expectedProfileId) {
      throw StateError(
        'Installed profile registry does not match the requested profile.',
      );
    }
  }
}
