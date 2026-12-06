import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../profiles/profile_id.dart';

/// Authenticated envelope for an already assembled profile backup payload.
///
/// The payload is encrypted in memory with AES-256-GCM. The 256-bit key must
/// be supplied by a separate key-management layer. This class deliberately
/// does not derive keys from passwords or store keys.
class EncryptedBackupContainer {
  EncryptedBackupContainer();

  static const List<int> _magic = [0x4d, 0x4d, 0x42, 0x4b]; // MMBK
  static const int _version = 1;
  static const int _nonceLength = 12;
  static const int _macLength = 16;
  static const int _maxProfileIdBytes = 1024;
  final AesGcm _cipher = AesGcm.with256bits();

  /// Encrypts [payload] for exactly one profile.
  ///
  /// [backupKey] must be 32 cryptographically-random bytes, or a 32-byte key
  /// derived by a separately reviewed KDF/key-management layer.
  Future<Uint8List> seal({
    required ProfileId profileId,
    required List<int> backupKey,
    required List<int> payload,
  }) async {
    _validateKey(backupKey);
    if (payload.isEmpty) {
      throw ArgumentError.value(
          payload.length, 'payload', 'Backup payload cannot be empty.');
    }
    final profileBytes = utf8.encode(profileId.value);
    if (profileBytes.isEmpty || profileBytes.length > _maxProfileIdBytes) {
      throw ArgumentError('Profile ID length is invalid.');
    }

    final nonce = _randomNonce();
    final aad = _authenticatedHeader(profileBytes);
    final secretKey = SecretKey(backupKey);
    late final SecretBox box;
    try {
      box = await _cipher.encrypt(
        payload,
        secretKey: secretKey,
        nonce: nonce,
        aad: aad,
      );
    } finally {
      secretKey.destroy();
    }

    return Uint8List.fromList([
      ...aad,
      ...box.nonce,
      ...box.mac.bytes,
      ...box.cipherText,
    ]);
  }

  /// Authenticates and decrypts a container for [expectedProfileId].
  ///
  /// A wrong key, modified bytes, unsupported version, malformed header, or
  /// another profile ID is rejected. No plaintext is returned before GCM
  /// authentication succeeds.
  Future<Uint8List> open({
    required List<int> container,
    required ProfileId expectedProfileId,
    required List<int> backupKey,
  }) async {
    _validateKey(backupKey);
    final minimum = _magic.length + 1 + 2 + 1 + _nonceLength + _macLength;
    if (container.length < minimum) {
      throw const FormatException('Backup container is truncated.');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (container[i] != _magic[i]) {
        throw const FormatException('Backup container header is invalid.');
      }
    }
    if (container[4] != _version) {
      throw const FormatException('Backup container version is unsupported.');
    }
    final profileLength = (container[5] << 8) | container[6];
    if (profileLength == 0 || profileLength > _maxProfileIdBytes) {
      throw const FormatException('Backup container profile field is invalid.');
    }
    final aadLength = 7 + profileLength;
    if (container.length < aadLength + _nonceLength + _macLength + 1) {
      throw const FormatException('Backup container is truncated.');
    }
    final profileBytes = container.sublist(7, aadLength);
    final embeddedProfile = utf8.decode(profileBytes, allowMalformed: false);
    if (embeddedProfile != expectedProfileId.value) {
      throw StateError('Backup belongs to a different profile.');
    }
    final aad = container.sublist(0, aadLength);
    final nonceStart = aadLength;
    final macStart = nonceStart + _nonceLength;
    final cipherStart = macStart + _macLength;
    try {
      final secretKey = SecretKey(backupKey);
      try {
        final clear = await _cipher.decrypt(
          SecretBox(
            container.sublist(cipherStart),
            nonce: container.sublist(nonceStart, macStart),
            mac: Mac(container.sublist(macStart, cipherStart)),
          ),
          secretKey: secretKey,
          aad: aad,
        );
        return Uint8List.fromList(clear);
      } finally {
        secretKey.destroy();
      }
    } on SecretBoxAuthenticationError {
      throw StateError('Backup key is incorrect or backup data was modified.');
    }
  }

  List<int> _authenticatedHeader(List<int> profileBytes) => [
        ..._magic,
        _version,
        (profileBytes.length >> 8) & 0xff,
        profileBytes.length & 0xff,
        ...profileBytes,
      ];

  void _validateKey(List<int> key) {
    if (key.length != 32) {
      throw ArgumentError.value(
          key.length, 'backupKey.length', 'A 256-bit backup key is required.');
    }
  }

  List<int> _randomNonce() {
    final random = _cipher.newNonce();
    // nonce generator is cryptographically secure and always 12 bytes for GCM.
    return random;
  }
}
