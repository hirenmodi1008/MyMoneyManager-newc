import '../../features/finance/data/encrypted_attachment_service.dart';
import '../security/profile_key_envelope_service.dart';
import 'profile_id.dart';
import 'profile_registry_snapshot_installation_service.dart';

/// Performs read-only authentication of all portable profile key material
/// before any destination key or registry state is written.
///
/// This is a preflight boundary, not the restore commit transaction. The
/// caller must serialize preflight and later installation and must not unlock
/// the profile until the database and receipt files have also been restored
/// and verified.
class CrossDeviceProfileRestorePreflightService {
  CrossDeviceProfileRestorePreflightService({
    required ProfileRegistrySnapshotInstallationService registryInstaller,
    required ProfileKeyEnvelopeService databaseKeyEnvelopes,
    required EncryptedAttachmentService receiptKeyService,
  })  : _registryInstaller = registryInstaller,
        _databaseKeyEnvelopes = databaseKeyEnvelopes,
        _receiptKeyService = receiptKeyService;

  final ProfileRegistrySnapshotInstallationService _registryInstaller;
  final ProfileKeyEnvelopeService _databaseKeyEnvelopes;
  final EncryptedAttachmentService _receiptKeyService;

  Future<CrossDeviceProfileRestorePreflightReport> verify({
    required ProfileId profileId,
    required List<int> recoveryEnvelopeBytes,
    required String recoveryKey,
    required List<int> encryptedProfileSnapshot,
    required String portableDatabaseKeyEnvelope,
    required String portableReceiptKeyEnvelope,
    required String verifiedMasterPassword,
  }) async {
    if (verifiedMasterPassword.isEmpty) {
      throw ArgumentError('A verified master password is required.');
    }
    if (_receiptKeyService.profileId.value != profileId.value) {
      throw StateError('Receipt-key service is bound to a different profile.');
    }
    if (portableDatabaseKeyEnvelope.trim().isEmpty ||
        portableReceiptKeyEnvelope.trim().isEmpty) {
      throw ArgumentError('Both portable key envelopes are required.');
    }

    // Verify registry recovery and profile binding without persisting anything.
    await _registryInstaller.verifyOnNewDevice(
      recoveryEnvelopeBytes: recoveryEnvelopeBytes,
      recoveryKey: recoveryKey,
      encryptedProfileSnapshot: encryptedProfileSnapshot,
      expectedProfileId: profileId.value,
    );

    // Existing destination keys are a hard stop. Do not attempt replacement.
    if (await _databaseKeyEnvelopes.contains(profileId)) {
      throw StateError(
        'A local database-key envelope already exists. Refusing restore preflight.',
      );
    }
    if (await _receiptKeyService.hasValidStoredKey()) {
      throw StateError(
        'A receipt key already exists. Refusing restore preflight.',
      );
    }

    // Authenticate both portable envelopes in memory. Returned buffers belong
    // to this method and are cleared even if a later validation fails.
    final databaseKey =
        await _databaseKeyEnvelopes.unwrapPortableDatabaseKeyEnvelope(
      profileId: profileId,
      envelope: portableDatabaseKeyEnvelope,
      verifiedMasterPassword: verifiedMasterPassword,
    );
    try {
      if (databaseKey.length != 32) {
        throw StateError('Portable database key is not 256 bits.');
      }

      final receiptKey = await _receiptKeyService.decryptPortableKeyEnvelope(
        envelope: portableReceiptKeyEnvelope,
        verifiedMasterPassword: verifiedMasterPassword,
      );
      try {
        if (receiptKey.length != 32) {
          throw StateError('Portable receipt key is not 256 bits.');
        }
      } finally {
        receiptKey.fillRange(0, receiptKey.length, 0);
      }
    } finally {
      databaseKey.fillRange(0, databaseKey.length, 0);
    }

    return CrossDeviceProfileRestorePreflightReport(
      profileId: profileId,
      registrySnapshotVerified: true,
      databaseKeyVerified: true,
      receiptKeyVerified: true,
    );
  }
}

/// Contains only non-secret validation outcomes. No key bytes or passwords are
/// retained in the report.
class CrossDeviceProfileRestorePreflightReport {
  const CrossDeviceProfileRestorePreflightReport({
    required this.profileId,
    required this.registrySnapshotVerified,
    required this.databaseKeyVerified,
    required this.receiptKeyVerified,
  });

  final ProfileId profileId;
  final bool registrySnapshotVerified;
  final bool databaseKeyVerified;
  final bool receiptKeyVerified;

  bool get isValid =>
      registrySnapshotVerified && databaseKeyVerified && receiptKeyVerified;
}
