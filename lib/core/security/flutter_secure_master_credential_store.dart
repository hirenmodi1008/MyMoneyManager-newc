import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'master_credential_store.dart';

/// Stores only the salted password verifier record in Keychain/Android secure
/// storage. The master password is never persisted.
class FlutterSecureMasterCredentialStore implements MasterCredentialStore {
  FlutterSecureMasterCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _key = 'mmm.security.master_verifier.v1';

  @override
  Future<String?> readRecord() => _storage.read(key: _key);

  @override
  Future<void> writeRecord(String record) =>
      _storage.write(key: _key, value: record);

  @override
  Future<void> deleteRecord() => _storage.delete(key: _key);
}
