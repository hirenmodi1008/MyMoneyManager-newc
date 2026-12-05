import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists only the user's acknowledgement state, never the recovery secret.
class RecoveryAcknowledgementStore {
  RecoveryAcknowledgementStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _key = 'mmm.recovery_key.acknowledged.v1';

  Future<bool> isAcknowledged() async =>
      await _storage.read(key: _key) == 'true';

  Future<void> markAcknowledged() async {
    await _storage.write(key: _key, value: 'true');
    if (await _storage.read(key: _key) != 'true') {
      throw StateError('Could not persist recovery-key acknowledgement.');
    }
  }

  /// Called only after an explicit, separately confirmed recovery-key reset.
  Future<void> clearForRecoveryReset() => _storage.delete(key: _key);
}
