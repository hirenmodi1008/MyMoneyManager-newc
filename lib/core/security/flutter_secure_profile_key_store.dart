import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../profiles/profile_id.dart';
import 'profile_key_store.dart';

/// Stores one random 256-bit database passphrase per profile.
///
/// Android storage is protected by flutter_secure_storage's Android
/// implementation; iOS uses Keychain. The database passphrase is never put in
/// preferences, files, logs, or the profile registry.
///
/// This is secure-storage-backed key storage, not a claim that raw key bytes
/// are hardware-bound or that StrongBox is guaranteed on every device.
class FlutterSecureProfileKeyStore implements ProfileKeyStore {
  FlutterSecureProfileKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _prefix = 'mmm.profile.dbkey.v1.';

  String _storageKey(ProfileId id) => '$_prefix${id.value}';

  @override
  Future<void> createWrappedKey(ProfileId profileId) async {
    if (await containsWrappedKey(profileId)) {
      throw StateError('A database key already exists for this profile.');
    }
    final random = Random.secure();
    final bytes =
        List<int>.generate(32, (_) => random.nextInt(256), growable: false);
    try {
      await _storage.write(
        key: _storageKey(profileId),
        value: base64UrlEncode(bytes),
      );
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  @override
  Future<List<int>> unwrapDatabaseKey(ProfileId profileId) async {
    final encoded = await _storage.read(key: _storageKey(profileId));
    if (encoded == null) {
      throw StateError('No database key exists for this profile.');
    }
    final bytes = base64Url.decode(encoded);
    try {
      if (bytes.length != 32) {
        throw StateError('Stored profile database key has an invalid length.');
      }
      return List<int>.from(bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  @override
  Future<void> deleteWrappedKey(ProfileId profileId) =>
      _storage.delete(key: _storageKey(profileId));

  @override
  Future<bool> containsWrappedKey(ProfileId profileId) async =>
      await _storage.containsKey(key: _storageKey(profileId));
}
