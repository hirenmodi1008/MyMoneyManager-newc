/// Persistence boundary for a password verifier record.
/// Implementations must use OS-protected secure storage, never preferences.
abstract interface class MasterCredentialStore {
  Future<String?> readRecord();
  Future<void> writeRecord(String record);
  Future<void> deleteRecord();
}
