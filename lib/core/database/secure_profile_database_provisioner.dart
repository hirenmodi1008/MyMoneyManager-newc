import '../profiles/profile_id.dart';
import '../security/profile_key_store.dart';
import 'profile_database.dart';

/// Creates the profile key and encrypted database as one guarded operation.
/// If database creation fails, it removes the partial database and key.
class SecureProfileDatabaseProvisioner {
  SecureProfileDatabaseProvisioner({
    required ProfileKeyStore keyStore,
    required ProfileDatabaseFactory databaseFactory,
  })  : _keyStore = keyStore,
        _databaseFactory = databaseFactory;

  final ProfileKeyStore _keyStore;
  final ProfileDatabaseFactory _databaseFactory;

  Future<ProfileDatabaseHandle> create(ProfileId profileId) async {
    if (await _keyStore.containsWrappedKey(profileId)) {
      throw StateError('Profile key already exists.');
    }
    await _keyStore.createWrappedKey(profileId);
    try {
      final key = await _keyStore.unwrapDatabaseKey(profileId);
      try {
        await _databaseFactory.createEmpty(profileId, key);
        return await _databaseFactory.open(profileId, key);
      } finally {
        key.fillRange(0, key.length, 0);
      }
    } catch (_) {
      try {
        await _databaseFactory.delete(profileId);
      } finally {
        await _keyStore.deleteWrappedKey(profileId);
      }
      rethrow;
    }
  }

  Future<ProfileDatabaseHandle> open(ProfileId profileId) async {
    final key = await _keyStore.unwrapDatabaseKey(profileId);
    try {
      final handle = await _databaseFactory.open(profileId, key);
      assertProfileOwnership(requested: profileId, handle: handle);
      return handle;
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  Future<void> delete(ProfileId profileId) async {
    // Delete the database before deleting its only decryption key. If the DB
    // deletion fails, retain the key so the user's data is not stranded.
    await _databaseFactory.delete(profileId);
    await _keyStore.deleteWrappedKey(profileId);
  }
}
