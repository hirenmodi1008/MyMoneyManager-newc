import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Holds a newly-created recovery secret only until the user confirms that an
/// offline copy has been made. The value is protected by platform secure storage.
abstract interface class PendingRecoveryKeyStore {
  Future<void> save(String recoveryKey);
  Future<String?> read();
  Future<void> clear();
}

class FlutterSecurePendingRecoveryKeyStore implements PendingRecoveryKeyStore {
  FlutterSecurePendingRecoveryKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _key = 'mmm.recovery_key.pending.v1';

  @override
  Future<void> save(String recoveryKey) =>
      _storage.write(key: _key, value: recoveryKey);

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
