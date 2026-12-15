import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'registry_encryption_key_provider.dart';

/// Registry key stored using the platform secure-storage plugin
/// (Android Keystore-backed storage / iOS Keychain).
class FlutterSecureRegistryKeyProvider
    implements WritableRegistryEncryptionKeyProvider {
  FlutterSecureRegistryKeyProvider({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _keyName = 'mmm.profile.registry.key.v1';

  @override
  Future<bool> hasStoredKey() async =>
      await _storage.read(key: _keyName) != null;

  @override
  Future<void> storeKey(List<int> keyBytes) async {
    if (keyBytes.length != 32) {
      throw ArgumentError.value(
          keyBytes.length, 'keyBytes', 'Registry key must be 256 bits.');
    }
    await _storage.write(key: _keyName, value: base64UrlEncode(keyBytes));
    final persisted = await _storage.read(key: _keyName);
    if (persisted == null) {
      throw StateError('Could not persist the recovered registry key.');
    }
    List<int>? verified;
    try {
      verified = base64Url.decode(persisted);
      if (verified.length != 32) {
        throw StateError('Could not persist the recovered registry key.');
      }
    } finally {
      if (verified != null) verified.fillRange(0, verified.length, 0);
    }
  }

  @override
  Future<List<int>> getOrCreateKey() async {
    final existing = await _storage.read(key: _keyName);
    if (existing != null) {
      final decoded = base64Url.decode(existing);
      try {
        if (decoded.length != 32) {
          throw StateError('Stored registry encryption key is invalid.');
        }
        return List<int>.unmodifiable(decoded);
      } finally {
        decoded.fillRange(0, decoded.length, 0);
      }
    }

    final random = Random.secure();
    final bytes =
        List<int>.generate(32, (_) => random.nextInt(256), growable: false);
    try {
      await _storage.write(key: _keyName, value: base64UrlEncode(bytes));
      // Read-after-write prevents continuing if secure storage did not persist.
      final persisted = await _storage.read(key: _keyName);
      if (persisted == null) {
        throw StateError('Could not persist the registry encryption key.');
      }
      final decoded = base64Url.decode(persisted);
      try {
        if (decoded.length != 32) {
          throw StateError('Could not persist the registry encryption key.');
        }
        return List<int>.unmodifiable(decoded);
      } finally {
        decoded.fillRange(0, decoded.length, 0);
      }
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }
}
