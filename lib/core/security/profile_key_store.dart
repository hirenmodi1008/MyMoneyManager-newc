import '../profiles/profile_id.dart';

/// Platform boundary for per-profile database key storage.
/// Production implementation uses Android encrypted storage and iOS Keychain.
/// The raw database key must never be persisted in preferences or logs.
abstract interface class ProfileKeyStore {
  Future<void> createWrappedKey(ProfileId profileId);
  Future<List<int>> unwrapDatabaseKey(ProfileId profileId);
  Future<void> deleteWrappedKey(ProfileId profileId);
  Future<bool> containsWrappedKey(ProfileId profileId);
}

/// No plaintext preferences or file-based fallback is permitted.
