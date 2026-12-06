import '../security/profile_key_envelope_service.dart';
import '../../features/finance/data/encrypted_attachment_service.dart';
import 'profile_id.dart';
import 'profile_registry.dart';

/// Installs a profile's portable receipt-encryption key on a new device.
///
/// Prerequisites are intentionally explicit: the profile must already exist
/// in the local registry and its SQLCipher database-key envelope must already
/// be installed. This service installs only the receipt key, not receipt files
/// or the database itself.
class ProfileReceiptKeyInstallationService {
  ProfileReceiptKeyInstallationService({
    required ProfileRegistry registry,
    required ProfileKeyEnvelopeService databaseKeyEnvelopes,
    required ReceiptKeyStorage receiptKeyStorage,
  })  : _registry = registry,
        _databaseKeyEnvelopes = databaseKeyEnvelopes,
        _receiptKeyStorage = receiptKeyStorage;

  final ProfileRegistry _registry;
  final ProfileKeyEnvelopeService _databaseKeyEnvelopes;
  final ReceiptKeyStorage _receiptKeyStorage;

  Future<void> installPortableKey({
    required ProfileId profileId,
    required String portableEnvelope,
    required String verifiedMasterPassword,
  }) async {
    if (verifiedMasterPassword.isEmpty) {
      throw ArgumentError('A verified master password is required.');
    }
    if (portableEnvelope.trim().isEmpty) {
      throw ArgumentError('Portable receipt-key envelope is required.');
    }

    final profiles = await _registry.listProfiles(includeArchived: true);
    final matches = profiles.where((profile) => profile.id == profileId.value);
    if (matches.length != 1) {
      throw StateError(
        'The target profile must exist exactly once in the installed profile registry.',
      );
    }

    if (!await _databaseKeyEnvelopes.contains(profileId)) {
      throw StateError(
        'Install the profile database key before installing its receipt key.',
      );
    }

    final attachmentService = EncryptedAttachmentService(
      profileId: profileId,
      keyStorage: _receiptKeyStorage,
    );
    await attachmentService.importPortableKeyEnvelope(
      envelope: portableEnvelope,
      verifiedMasterPassword: verifiedMasterPassword,
    );

    if (!await attachmentService.hasValidStoredKey()) {
      throw StateError('Installed receipt key could not be read back.');
    }
  }
}
