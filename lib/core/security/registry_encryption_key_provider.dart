/// Supplies the 256-bit key used only for the encrypted profile registry.
/// Implementations must keep the key in platform-protected secure storage.
abstract interface class RegistryEncryptionKeyProvider {
  Future<List<int>> getOrCreateKey();
}

/// Implemented by secure stores that can import a key recovered offline.
abstract interface class WritableRegistryEncryptionKeyProvider
    implements RegistryEncryptionKeyProvider {
  Future<void> storeKey(List<int> keyBytes);

  /// Reports whether a key is already persisted without creating one.
  Future<bool> hasStoredKey();
}
