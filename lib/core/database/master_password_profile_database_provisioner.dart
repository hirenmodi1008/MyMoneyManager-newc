import 'dart:math';

import '../profiles/profile_id.dart';
import '../security/master_credential_service.dart';
import '../security/profile_key_envelope_service.dart';
import 'profile_database.dart';

/// Creates and opens SQLCipher profiles using master-password-wrapped keys.
/// Unlike the legacy ProfileKeyStore provisioner, this class never persists
/// raw database-key bytes. The caller must keep the verified password only in
/// memory and clear UI state after the operation completes.
class MasterPasswordProfileDatabaseProvisioner {
  MasterPasswordProfileDatabaseProvisioner({
    required MasterCredentialService credentials,
    required ProfileKeyEnvelopeService envelopes,
    required ProfileDatabaseFactory databaseFactory,
    Random? random,
  })  : _credentials = credentials,
        _envelopes = envelopes,
        _databaseFactory = databaseFactory,
        _random = random ?? Random.secure();

  final MasterCredentialService _credentials;
  final ProfileKeyEnvelopeService _envelopes;
  final ProfileDatabaseFactory _databaseFactory;
  final Random _random;

  Future<ProfileDatabaseHandle> create({
    required ProfileId profileId,
    required String verifiedMasterPassword,
  }) async {
    if (!await _credentials.verify(verifiedMasterPassword)) {
      throw StateError('Master password verification failed.');
    }
    if (await _envelopes.contains(profileId)) {
      throw StateError(
          'A wrapped database key already exists for this profile.');
    }

    final databaseKey =
        List<int>.generate(32, (_) => _random.nextInt(256), growable: false);
    var envelopeCreated = false;
    var databaseCreationStarted = false;
    ProfileDatabaseHandle? openedHandle;
    try {
      await _envelopes.wrapDatabaseKey(
        profileId: profileId,
        databaseKey: databaseKey,
        verifiedMasterPassword: verifiedMasterPassword,
      );
      envelopeCreated = true;
      // Set before the call because createEmpty may partially create storage
      // and then throw. Earlier envelope/KDF failures must never delete a
      // database that this provisioning attempt did not create.
      databaseCreationStarted = true;
      await _databaseFactory.createEmpty(profileId, databaseKey);
      openedHandle = await _databaseFactory.open(profileId, databaseKey);
      assertProfileOwnership(requested: profileId, handle: openedHandle);
      final createdHandle = openedHandle;
      openedHandle = null;
      return createdHandle;
    } catch (_) {
      // If open returned a handle but ownership validation failed, close that
      // native handle before attempting to delete its database. If close fails,
      // stop compensation and preserve the wrapped key for recovery.
      final invalidHandle = openedHandle;
      if (invalidHandle != null) {
        await invalidHandle.close();
        openedHandle = null;
      }
      if (databaseCreationStarted) {
        try {
          await _databaseFactory.delete(profileId);
        } catch (_) {
          // Keep the envelope if database deletion failed: retaining the key
          // gives recovery a chance if a partial database file remains.
          rethrow;
        }
      }
      if (envelopeCreated) await _envelopes.delete(profileId);
      rethrow;
    } finally {
      // The provisioner owns this transient key buffer. Clear it on success,
      // open failure, and cleanup failure after all factory calls complete.
      databaseKey.fillRange(0, databaseKey.length, 0);
    }
  }

  Future<ProfileDatabaseHandle> open({
    required ProfileId profileId,
    required String masterPassword,
  }) async {
    if (!await _credentials.verify(masterPassword)) {
      throw StateError('Master password is incorrect.');
    }
    final key = await _envelopes.unwrapDatabaseKey(
      profileId: profileId,
      verifiedMasterPassword: masterPassword,
    );
    try {
      final handle = await _databaseFactory.open(profileId, key);
      assertProfileOwnership(requested: profileId, handle: handle);
      return handle;
    } finally {
      // The unwrapped raw key is no longer needed once the factory call ends.
      key.fillRange(0, key.length, 0);
    }
  }

  /// Whether a wrapped key remains for a profile after a failed create.
  ///
  /// A retained envelope is deliberately treated as recoverable state. The
  /// caller must not remove the registry entry while this returns true.
  Future<bool> hasRecoverableDatabaseKey(ProfileId profileId) =>
      _envelopes.contains(profileId);

  Future<void> delete(ProfileId profileId) async {
    // Preserve the wrapped key if DB deletion fails, avoiding data lockout.
    await _databaseFactory.delete(profileId);
    await _envelopes.delete(profileId);
  }
}
