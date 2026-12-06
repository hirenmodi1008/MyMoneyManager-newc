import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'master_credential_store.dart';

/// Password verifier using PBKDF2-HMAC-SHA256 and a fresh 256-bit salt.
/// This verifies a credential only. It does not encrypt or release DB keys.
class MasterCredentialService {
  MasterCredentialService({
    required MasterCredentialStore store,
    Pbkdf2? derivation,
    Random? random,
  })  : _store = store,
        _derivation = derivation ??
            Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 310000, bits: 256),
        _random = random ?? Random.secure();

  final MasterCredentialStore _store;
  final Pbkdf2 _derivation;
  final Random _random;

  static const _version = 1;
  static const _saltLength = 32;
  static const _derivedLength = 32;

  Future<bool> get isConfigured async => await _store.readRecord() != null;

  Future<void> setMasterPassword(String password) async {
    _validatePassword(password);
    if (await isConfigured) {
      throw StateError('A master password is already configured.');
    }
    final salt = List<int>.generate(_saltLength, (_) => _random.nextInt(256));
    final verifier = await _derive(password, salt);
    final record = <String, Object>{
      'v': _version,
      'kdf': 'pbkdf2-hmac-sha256',
      'iterations': 310000,
      'salt': base64UrlEncode(salt),
      'verifier': base64UrlEncode(verifier),
    };
    await _store.writeRecord(base64UrlEncode(utf8.encode(jsonEncode(record))));
  }

  Future<bool> verify(String password) async {
    final encoded = await _store.readRecord();
    if (encoded == null) return false;
    try {
      final decoded = jsonDecode(utf8.decode(base64Url.decode(encoded)));
      if (decoded is! Map<String, dynamic> ||
          decoded['v'] != _version ||
          decoded['kdf'] != 'pbkdf2-hmac-sha256' ||
          decoded['iterations'] != 310000 ||
          decoded['salt'] is! String ||
          decoded['verifier'] is! String) {
        return false;
      }
      final salt = base64Url.decode(decoded['salt'] as String);
      final expected = base64Url.decode(decoded['verifier'] as String);
      if (salt.length != _saltLength || expected.length != _derivedLength) {
        return false;
      }
      final actual = await _derive(password, salt);
      return _constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  Future<void> removeCredential() => _store.deleteRecord();

  Future<List<int>> _derive(String password, List<int> salt) async {
    final key = await _derivation.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    return key.extractBytes();
  }

  void _validatePassword(String password) {
    if (password.runes.length < 10) {
      throw ArgumentError(
          'Master password must contain at least 10 characters.');
    }
    if (password.trim().isEmpty) {
      throw ArgumentError('Master password cannot be empty.');
    }
  }

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}
