import '../security/profile_key_envelope_service.dart';
import 'profile_registry.dart';
import 'profile_id.dart';

/// Installs a portable SQLCipher database key only for a profile that has
/// already been installed in the encrypted profile registry on this device.
///
/// The portable envelope is authenticated with the verified master password,
/// re-wrapped using this installation's local credential salt, and read back
/// through the normal local unwrap path before success is returned.
class ProfileDatabaseKeyInstallationService {
  ProfileDatabaseKeyInstallationService({
    required ProfileRegistry registry,
    required ProfileKeyEnvelopeService keyEnvelopes,
  })  : _registry = registry,
        _keyEnvelopes = keyEnvelopes;

  final ProfileRegistry _registry;
  final ProfileKeyEnvelopeService _keyEnvelopes;

  Future<void> installPortableKey({
    required ProfileId profileId,
    required String portableEnvelope,
    required String verifiedMasterPassword,
  }) async {
    if (verifiedMasterPassword.isEmpty) {
      throw ArgumentError('A verified master password is required.');
    }
    if (portableEnvelope.trim().isEmpty) {
      throw ArgumentError('Portable database-key envelope is required.');
    }

    final profiles = await _registry.listProfiles(includeArchived: true);
    final matches = profiles.where((profile) => profile.id == profileId.value);
    if (matches.length != 1) {
      throw StateError(
        'The target profile must exist exactly once in the installed profile registry.',
      );
    }

    await _keyEnvelopes.importPortableDatabaseKeyEnvelope(
      profileId: profileId,
      envelope: portableEnvelope,
      verifiedMasterPassword: verifiedMasterPassword,
    );

    // Verify that the imported key is now readable through the normal
    // device-local envelope, then clear this transient copy.
    final installedKey = List<int>.from(
      await _keyEnvelopes.unwrapDatabaseKey(
        profileId: profileId,
        verifiedMasterPassword: verifiedMasterPassword,
      ),
    );
    try {
      if (installedKey.length != 32) {
        throw StateError('Installed SQLCipher key is not 256 bits.');
      }
    } finally {
      installedKey.fillRange(0, installedKey.length, 0);
    }
  }
}
