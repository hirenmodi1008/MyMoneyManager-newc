import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../profiles/profile_id.dart';
import 'encrypted_backup_container.dart';

/// Password-based wrapper around [EncryptedBackupContainer].
///
/// Uses PBKDF2-HMAC-SHA256 with a fresh 128-bit salt and a fixed work factor.
/// KDF parameters are deliberately fixed and validated before derivation so an
/// untrusted backup cannot request an excessive iteration count. This class
/// does not store the password or derived key.
class PasswordProtectedBackupService {
  PasswordProtectedBackupService({
    EncryptedBackupContainer? container,
    Pbkdf2? derivation,
    Random? random,
  })  : _container = container ?? EncryptedBackupContainer(),
        _derivation = derivation ??
            Pbkdf2(
                macAlgorithm: Hmac.sha256(),
                iterations: _iterations,
                bits: 256),
        _random = random ?? Random.secure();

  final EncryptedBackupContainer _container;
  final Pbkdf2 _derivation;
  final Random _random;

  static const List<int> _magic = [0x4d, 0x4d, 0x50, 0x42]; // MMPB
  static const int _version = 1;
  static const int _iterations = 310000;
  static const int _saltLength = 16;
  static const int _headerLength = 4 + 1 + 4 + _saltLength;

  /// Creates a password-protected backup. The password must be retained by
  /// the user: there is no server-side password reset for this file format.
  Future<Uint8List> seal({
    required ProfileId profileId,
    required String password,
    required List<int> payload,
  }) async {
    _validatePassword(password);
    if (payload.isEmpty) {
      throw ArgumentError.value(
          payload.length, 'payload', 'Backup payload cannot be empty.');
    }

    final salt = List<int>.generate(_saltLength, (_) => _random.nextInt(256));
    final key = await _deriveKey(password, salt);
    try {
      final encrypted = await _container.seal(
        profileId: profileId,
        backupKey: key,
        payload: payload,
      );
      return Uint8List.fromList([
        ..._magic,
        _version,
        (_iterations >> 24) & 0xff,
        (_iterations >> 16) & 0xff,
        (_iterations >> 8) & 0xff,
        _iterations & 0xff,
        ...salt,
        ...encrypted,
      ]);
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  /// Opens a password-protected backup for exactly [expectedProfileId].
  /// No plaintext is returned unless the inner AES-GCM authentication passes.
  Future<Uint8List> open({
    required List<int> backup,
    required ProfileId expectedProfileId,
    required String password,
  }) async {
    _validatePassword(password);
    if (backup.length <= _headerLength) {
      throw const FormatException('Password-protected backup is truncated.');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (backup[i] != _magic[i]) {
        throw const FormatException(
            'Password-protected backup header is invalid.');
      }
    }
    if (backup[4] != _version) {
      throw const FormatException(
          'Password-protected backup version is unsupported.');
    }
    final iterations =
        (backup[5] << 24) | (backup[6] << 16) | (backup[7] << 8) | backup[8];
    if (iterations != _iterations) {
      throw const FormatException(
          'Password-protected backup KDF parameters are unsupported.');
    }

    final salt = backup.sublist(9, _headerLength);
    if (salt.length != _saltLength) {
      throw const FormatException('Password-protected backup salt is invalid.');
    }
    final key = await _deriveKey(password, salt);
    try {
      return await _container.open(
        container: backup.sublist(_headerLength),
        expectedProfileId: expectedProfileId,
        backupKey: key,
      );
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  Future<List<int>> _deriveKey(String password, List<int> salt) async {
    final passwordBytes = utf8.encode(password);
    try {
      final passwordKey = SecretKey(passwordBytes);
      try {
        final derived = await _derivation.deriveKey(
          secretKey: passwordKey,
          nonce: salt,
        );
        try {
          return List<int>.from(await derived.extractBytes());
        } finally {
          derived.destroy();
        }
      } finally {
        passwordKey.destroy();
      }
    } finally {
      passwordBytes.fillRange(0, passwordBytes.length, 0);
    }
  }

  void _validatePassword(String password) {
    if (password.trim().isEmpty || password.runes.length < 12) {
      throw ArgumentError(
          'Backup password must contain at least 12 characters.');
    }
  }
}
