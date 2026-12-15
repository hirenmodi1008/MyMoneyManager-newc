import '../profiles/profile_id.dart';
import 'master_credential_service.dart';
import 'profile_key_envelope_service.dart';
import 'profile_key_store.dart';

enum ProfileKeyMigrationResult { migrated, alreadyMigrated }

/// Moves a legacy secure-storage database key into a master-password-wrapped
/// envelope. The legacy key is deleted only after the new envelope is written
/// and successfully unwrapped to the exact same 32 bytes.
///
/// This migrator does not read or rewrite the SQLCipher database file. It
/// changes only the key-storage representation, preserving the database key.
class ProfileKeyMigrator {
  ProfileKeyMigrator({
    required ProfileKeyStore legacyKeyStore,
    required ProfileKeyEnvelopeService envelopes,
    required MasterCredentialService credentials,
  })  : _legacyKeyStore = legacyKeyStore,
        _envelopes = envelopes,
        _credentials = credentials;

  final ProfileKeyStore _legacyKeyStore;
  final ProfileKeyEnvelopeService _envelopes;
  final MasterCredentialService _credentials;

  Future<ProfileKeyMigrationResult> migrate({
    required ProfileId profileId,
    required String masterPassword,
  }) async {
    if (!await _credentials.verify(masterPassword)) {
      throw StateError('Master password verification failed.');
    }

    final hasLegacy = await _legacyKeyStore.containsWrappedKey(profileId);
    final hasEnvelope = await _envelopes.contains(profileId);

    if (!hasLegacy && hasEnvelope) {
      return ProfileKeyMigrationResult.alreadyMigrated;
    }
    if (!hasLegacy) {
      throw StateError('No legacy key exists for this profile.');
    }

    // Own a mutable buffer because store implementations may return an
    // unmodifiable view. Only this copy is cleared by the migrator.
    final legacyKey = List<int>.from(
      await _legacyKeyStore.unwrapDatabaseKey(profileId),
    );
    List<int>? migratedKey;
    try {
      if (legacyKey.length != 32) {
        throw StateError('Legacy profile database key has an invalid length.');
      }

      if (!hasEnvelope) {
        await _envelopes.wrapDatabaseKey(
          profileId: profileId,
          databaseKey: legacyKey,
          verifiedMasterPassword: masterPassword,
        );
      }

      // Verify both newly-created and previously-created envelopes before
      // deleting the old key. This also makes retries safe if deletion failed.
      migratedKey = await _envelopes.unwrapDatabaseKey(
        profileId: profileId,
        verifiedMasterPassword: masterPassword,
      );
      if (!_constantTimeEquals(legacyKey, migratedKey)) {
        throw StateError('Wrapped key does not match the legacy database key.');
      }

      await _legacyKeyStore.deleteWrappedKey(profileId);
      return hasEnvelope
          ? ProfileKeyMigrationResult.alreadyMigrated
          : ProfileKeyMigrationResult.migrated;
    } finally {
      legacyKey.fillRange(0, legacyKey.length, 0);
      migratedKey?.fillRange(0, migratedKey.length, 0);
    }
  }

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}
