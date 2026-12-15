import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../profiles/profile_id.dart';
import 'master_credential_store.dart';

/// Encrypts each profile's random SQLCipher key with a key derived from the
/// configured master password. Callers MUST verify the password first.
/// This is an envelope primitive; it is not yet wired into app-wide unlock.
class ProfileKeyEnvelopeService {
  ProfileKeyEnvelopeService({
    required MasterCredentialStore credentialStore,
    required ProfileKeyEnvelopeStore envelopeStore,
    Pbkdf2? pbkdf2,
    AesGcm? aead,
    Random? random,
  })  : _credentialStore = credentialStore,
        _envelopeStore = envelopeStore,
        _pbkdf2 = pbkdf2 ??
            Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 310000, bits: 256),
        _aead = aead ?? AesGcm.with256bits(),
        _random = random ?? Random.secure();

  final MasterCredentialStore _credentialStore;
  final ProfileKeyEnvelopeStore _envelopeStore;
  final Pbkdf2 _pbkdf2;
  final AesGcm _aead;
  final Random _random;

  static const _version = 1;
  static const _iterations = 310000;

  Future<void> wrapDatabaseKey({
    required ProfileId profileId,
    required List<int> databaseKey,
    required String verifiedMasterPassword,
  }) async {
    if (databaseKey.length != 32) {
      throw ArgumentError('SQLCipher database keys must be 32 bytes.');
    }
    if (await _envelopeStore.contains(profileId)) {
      throw StateError('A wrapped key already exists for this profile.');
    }
    final wrappingKey = await _deriveWrappingKey(verifiedMasterPassword);
    final wrappingSecret = SecretKey(wrappingKey);
    final nonce = List<int>.generate(12, (_) => _random.nextInt(256));
    try {
      final aad = _aad(profileId);
      final box = await _aead.encrypt(
        databaseKey,
        secretKey: wrappingSecret,
        nonce: nonce,
        aad: aad,
      );
      final record = <String, Object>{
        'v': _version,
        'nonce': base64UrlEncode(nonce),
        'ciphertext': base64UrlEncode(box.cipherText),
        'mac': base64UrlEncode(box.mac.bytes),
      };
      await _envelopeStore.write(
        profileId,
        base64UrlEncode(utf8.encode(jsonEncode(record))),
      );
    } finally {
      wrappingSecret.destroy();
      wrappingKey.fillRange(0, wrappingKey.length, 0);
      nonce.fillRange(0, nonce.length, 0);
    }
  }

  /// Returns key bytes only in memory. Wrong password, tampering, or profile
  /// substitution fails AES-GCM authentication.
  Future<List<int>> unwrapDatabaseKey({
    required ProfileId profileId,
    required String verifiedMasterPassword,
  }) async {
    final encoded = await _envelopeStore.read(profileId);
    if (encoded == null) {
      throw StateError('No wrapped key exists for this profile.');
    }
    List<int>? encodedBytes;
    List<int>? nonce;
    List<int>? cipherText;
    List<int>? mac;
    try {
      encodedBytes = base64Url.decode(encoded);
      final decoded = jsonDecode(utf8.decode(encodedBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['v'] != _version ||
          decoded['nonce'] is! String ||
          decoded['ciphertext'] is! String ||
          decoded['mac'] is! String) {
        throw const FormatException('Invalid key envelope.');
      }
      nonce = base64Url.decode(decoded['nonce'] as String);
      cipherText = base64Url.decode(decoded['ciphertext'] as String);
      mac = base64Url.decode(decoded['mac'] as String);
      if (nonce.length != 12 || cipherText.length != 32 || mac.length != 16) {
        throw const FormatException('Invalid key envelope lengths.');
      }
      final key = await _deriveWrappingKey(verifiedMasterPassword);
      final wrappingSecret = SecretKey(key);
      List<int>? clear;
      try {
        clear = await _aead.decrypt(
          SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
          secretKey: wrappingSecret,
          aad: _aad(profileId),
        );
        if (clear.length != 32) {
          throw const FormatException('Invalid database key length.');
        }
        return List<int>.from(clear);
      } finally {
        if (clear != null) clear.fillRange(0, clear.length, 0);
        wrappingSecret.destroy();
        key.fillRange(0, key.length, 0);
      }
    } on SecretBoxAuthenticationError {
      throw StateError(
          'Master password is incorrect or the key envelope was modified.');
    } on FormatException {
      rethrow;
    } finally {
      if (encodedBytes != null) {
        encodedBytes.fillRange(0, encodedBytes.length, 0);
      }
      if (nonce != null) nonce.fillRange(0, nonce.length, 0);
      if (cipherText != null) cipherText.fillRange(0, cipherText.length, 0);
      if (mac != null) mac.fillRange(0, mac.length, 0);
    }
  }

  /// Exports a portable database-key envelope whose KDF salt is stored inside
  /// the envelope. Unlike the device-local envelope, this can be opened on a
  /// second installation using the same master password.
  Future<String> exportPortableDatabaseKeyEnvelope({
    required ProfileId profileId,
    required String verifiedMasterPassword,
  }) async {
    final databaseKey = List<int>.from(await unwrapDatabaseKey(
      profileId: profileId,
      verifiedMasterPassword: verifiedMasterPassword,
    ));
    try {
      final salt = List<int>.generate(32, (_) => _random.nextInt(256));
      final nonce = List<int>.generate(12, (_) => _random.nextInt(256));
      final wrappingKey = await _derivePortableWrappingKey(
        verifiedMasterPassword,
        salt,
      );
      try {
        final wrappingSecret = SecretKey(wrappingKey);
        late final SecretBox box;
        try {
          box = await _aead.encrypt(
            databaseKey,
            secretKey: wrappingSecret,
            nonce: nonce,
            aad: utf8
                .encode('MMM|portable-profile-db-key|v1|${profileId.value}'),
          );
        } finally {
          wrappingSecret.destroy();
        }
        return base64UrlEncode(utf8.encode(jsonEncode({
          'v': 1,
          'profile': profileId.value,
          'kdf': 'pbkdf2-hmac-sha256',
          'iterations': _iterations,
          'salt': base64UrlEncode(salt),
          'nonce': base64UrlEncode(nonce),
          'ciphertext': base64UrlEncode(box.cipherText),
          'mac': base64UrlEncode(box.mac.bytes),
        })));
      } finally {
        wrappingKey.fillRange(0, wrappingKey.length, 0);
        salt.fillRange(0, salt.length, 0);
        nonce.fillRange(0, nonce.length, 0);
      }
    } finally {
      databaseKey.fillRange(0, databaseKey.length, 0);
    }
  }

  /// Opens a portable database-key envelope without writing it to local secure
  /// storage. The caller owns and must clear the returned transient key bytes.
  Future<List<int>> unwrapPortableDatabaseKeyEnvelope({
    required ProfileId profileId,
    required String envelope,
    required String verifiedMasterPassword,
  }) async {
    List<int>? encodedBytes;
    List<int>? salt;
    List<int>? nonce;
    List<int>? ciphertext;
    List<int>? mac;
    List<int>? wrappingKey;
    List<int>? clear;
    SecretKey? wrappingSecret;
    try {
      encodedBytes = base64Url.decode(envelope);
      final decoded = jsonDecode(utf8.decode(encodedBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['v'] != 1 ||
          decoded['profile'] != profileId.value ||
          decoded['kdf'] != 'pbkdf2-hmac-sha256' ||
          decoded['iterations'] != _iterations ||
          decoded['salt'] is! String ||
          decoded['nonce'] is! String ||
          decoded['ciphertext'] is! String ||
          decoded['mac'] is! String) {
        throw const FormatException(
            'Invalid or incompatible portable database-key envelope.');
      }
      salt = base64Url.decode(decoded['salt'] as String);
      nonce = base64Url.decode(decoded['nonce'] as String);
      ciphertext = base64Url.decode(decoded['ciphertext'] as String);
      mac = base64Url.decode(decoded['mac'] as String);
      if (salt.length != 32 ||
          nonce.length != 12 ||
          ciphertext.length != 32 ||
          mac.length != 16) {
        throw const FormatException(
            'Invalid portable database-key envelope lengths.');
      }
      wrappingKey = await _derivePortableWrappingKey(
        verifiedMasterPassword,
        salt,
      );
      wrappingSecret = SecretKey(wrappingKey);
      clear = await _aead.decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
        secretKey: wrappingSecret,
        aad: utf8
            .encode('MMM|portable-profile-db-key|v1|${profileId.value}'),
      );
      if (clear.length != 32) {
        throw const FormatException(
            'Portable database key must be 256 bits.');
      }
      return List<int>.from(clear);
    } on SecretBoxAuthenticationError {
      throw StateError(
          'Master password is incorrect or portable database-key envelope was modified.');
    } finally {
      if (wrappingSecret != null) wrappingSecret.destroy();
      if (clear != null) clear.fillRange(0, clear.length, 0);
      if (wrappingKey != null) {
        wrappingKey.fillRange(0, wrappingKey.length, 0);
      }
      if (encodedBytes != null) {
        encodedBytes.fillRange(0, encodedBytes.length, 0);
      }
      if (salt != null) salt.fillRange(0, salt.length, 0);
      if (nonce != null) nonce.fillRange(0, nonce.length, 0);
      if (ciphertext != null) ciphertext.fillRange(0, ciphertext.length, 0);
      if (mac != null) mac.fillRange(0, mac.length, 0);
    }
  }

  /// Installs a portable database-key envelope into this device's local
  /// secure envelope store. The destination must have a configured master
  /// credential, and callers must verify [verifiedMasterPassword] first.
  ///
  /// Existing local envelopes are never overwritten. The portable key exists
  /// only transiently in memory and is cleared after the local envelope write.
  Future<void> importPortableDatabaseKeyEnvelope({
    required ProfileId profileId,
    required String envelope,
    required String verifiedMasterPassword,
  }) async {
    if (verifiedMasterPassword.isEmpty) {
      throw ArgumentError('A verified master password is required.');
    }
    if (await _envelopeStore.contains(profileId)) {
      throw StateError(
        'A local database-key envelope already exists. Refusing to overwrite it.',
      );
    }
    final databaseKey = await unwrapPortableDatabaseKeyEnvelope(
      profileId: profileId,
      envelope: envelope,
      verifiedMasterPassword: verifiedMasterPassword,
    );
    try {
      // wrapDatabaseKey derives against this installation's credential record,
      // so the imported key becomes usable by the normal local unlock flow.
      await wrapDatabaseKey(
        profileId: profileId,
        databaseKey: databaseKey,
        verifiedMasterPassword: verifiedMasterPassword,
      );
    } finally {
      databaseKey.fillRange(0, databaseKey.length, 0);
    }
  }

  Future<List<int>> _derivePortableWrappingKey(
    String password,
    List<int> salt,
  ) async {
    final passwordBytes = utf8.encode(password);
    final passwordSecret = SecretKey(passwordBytes);
    try {
      final base = await _pbkdf2.deriveKey(
        secretKey: passwordSecret,
        nonce: salt,
      );
      try {
        final separated = await Hkdf(
          hmac: Hmac.sha256(),
          outputLength: 32,
        ).deriveKey(
          secretKey: base,
          nonce: const [],
          info: utf8.encode('MyMoneyManager/portable-profile-db-key-wrap/v1'),
        );
        try {
          return List<int>.from(await separated.extractBytes());
        } finally {
          separated.destroy();
        }
      } finally {
        base.destroy();
      }
    } finally {
      passwordSecret.destroy();
      passwordBytes.fillRange(0, passwordBytes.length, 0);
    }
  }

  Future<void> delete(ProfileId profileId) => _envelopeStore.delete(profileId);
  Future<bool> contains(ProfileId profileId) =>
      _envelopeStore.contains(profileId);

  /// Returns envelope ids when the backing store supports inventory.
  /// A null result means enumeration is not supported by this store.
  Future<Set<ProfileId>?> listProfileIdsWithEnvelopes() async {
    final store = _envelopeStore;
    if (store is! ProfileKeyEnvelopeInventory) return null;
    return (store as ProfileKeyEnvelopeInventory).listProfileIdsWithEnvelopes();
  }

  Future<List<int>> _deriveWrappingKey(String password) async {
    final encoded = await _credentialStore.readRecord();
    if (encoded == null) {
      throw StateError('Master password is not configured.');
    }
    List<int>? encodedBytes;
    List<int>? salt;
    List<int>? passwordBytes;
    SecretKey? passwordSecret;
    try {
      encodedBytes = base64Url.decode(encoded);
      final decoded = jsonDecode(utf8.decode(encodedBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['v'] != 1 ||
          decoded['kdf'] != 'pbkdf2-hmac-sha256' ||
          decoded['iterations'] != _iterations ||
          decoded['salt'] is! String) {
        throw StateError('Master credential record is invalid or unsupported.');
      }
      salt = base64Url.decode(decoded['salt'] as String);
      if (salt.length != 32) {
        throw StateError('Master credential salt is invalid.');
      }
      passwordBytes = utf8.encode(password);
      passwordSecret = SecretKey(passwordBytes);
      final base = await _pbkdf2.deriveKey(
        secretKey: passwordSecret,
        nonce: salt,
      );
      try {
        final separated = await Hkdf(
          hmac: Hmac.sha256(),
          outputLength: 32,
        ).deriveKey(
          secretKey: base,
          nonce: const [],
          info: utf8.encode('MyMoneyManager/profile-db-key-wrap/v1'),
        );
        try {
          return List<int>.from(await separated.extractBytes());
        } finally {
          separated.destroy();
        }
      } finally {
        base.destroy();
      }
    } finally {
      if (passwordSecret != null) passwordSecret.destroy();
      if (passwordBytes != null) {
        passwordBytes.fillRange(0, passwordBytes.length, 0);
      }
      if (salt != null) salt.fillRange(0, salt.length, 0);
      if (encodedBytes != null) {
        encodedBytes.fillRange(0, encodedBytes.length, 0);
      }
    }
  }

  List<int> _aad(ProfileId id) =>
      utf8.encode('MMM|profile-db-key|v$_version|${id.value}');
}

abstract interface class ProfileKeyEnvelopeStore {
  Future<String?> read(ProfileId profileId);
  Future<void> write(ProfileId profileId, String envelope);
  Future<void> delete(ProfileId profileId);
  Future<bool> contains(ProfileId profileId);
}

/// Optional capability for stores that can enumerate wrapped-key records.
/// Kept separate so test and custom stores are not forced to implement a
/// platform-specific listing operation.
abstract interface class ProfileKeyEnvelopeInventory {
  Future<Set<ProfileId>> listProfileIdsWithEnvelopes();
}
