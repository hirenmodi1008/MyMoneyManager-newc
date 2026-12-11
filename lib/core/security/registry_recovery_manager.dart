import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'registry_encryption_key_provider.dart';
import 'pending_recovery_key_store.dart';

/// Creates and consumes an offline recovery key for the encrypted profile
/// registry. The recovery key is a random 256-bit secret, not a password.
/// The UI must display the pending value and clear it only after acknowledgement.
class RegistryRecoveryManager {
  RegistryRecoveryManager({
    required WritableRegistryEncryptionKeyProvider keyStore,
    Directory? directory,
    PendingRecoveryKeyStore? pendingKeyStore,
  })  : _keyStore = keyStore,
        _directoryOverride = directory,
        _pendingKeyStore =
            pendingKeyStore ?? FlutterSecurePendingRecoveryKeyStore();

  final WritableRegistryEncryptionKeyProvider _keyStore;
  final Directory? _directoryOverride;
  final PendingRecoveryKeyStore _pendingKeyStore;
  static const _fileName = 'profile_registry.recovery';
  static const _magic = <int>[0x4d, 0x4d, 0x52, 0x4b]; // MMRK
  static const _version = 1;
  static const _nonceLength = 12;
  static const _macLength = 16;
  static const _aad = <int>[..._magic, _version];
  final AesGcm _cipher = AesGcm.with256bits();

  Future<Directory> _directory() async =>
      _directoryOverride ?? await getApplicationSupportDirectory();

  /// Creates a recovery key and persists an authenticated envelope.
  /// The caller must show the returned secret once and never log it.
  Future<String> createRecoveryKey() async {
    final directory = await _directory();
    await directory.create(recursive: true);
    final envelopeFile = File(path.join(directory.path, _fileName));
    if (await envelopeFile.exists()) {
      throw StateError(
          'A recovery key is already configured. Resume setup or recover it.');
    }

    final registryKey = List<int>.from(await _keyStore.getOrCreateKey());
    final random = Random.secure();
    final recoveryBytes = List<int>.generate(32, (_) => random.nextInt(256));
    final recoveryKey = base64UrlEncode(recoveryBytes).replaceAll('=', '');
    final nonce = List<int>.generate(_nonceLength, (_) => random.nextInt(256));
    final recoverySecret = SecretKey(recoveryBytes);
    final temp = File(path.join(directory.path, 'registry_recovery.tmp'));
    var pendingSaved = false;
    try {
      if (registryKey.length != 32) {
        throw StateError('Registry key must be 256 bits.');
      }
      // Persist the pending secret before committing the envelope. If the app
      // is interrupted, setup can resume and display the same key.
      await _pendingKeyStore.save(recoveryKey);
      pendingSaved = true;
      final box = await _cipher.encrypt(
        registryKey,
        secretKey: recoverySecret,
        nonce: nonce,
        aad: _aad,
      );
      final bytes = <int>[
        ..._aad,
        ...box.nonce,
        ...box.mac.bytes,
        ...box.cipherText
      ];
      await temp.writeAsBytes(bytes, flush: true);
      if (await envelopeFile.exists()) {
        throw StateError('A recovery envelope already exists.');
      }
      await temp.rename(envelopeFile.path);
      return recoveryKey;
    } catch (_) {
      if (pendingSaved) await _pendingKeyStore.clear();
      rethrow;
    } finally {
      recoverySecret.destroy();
      registryKey.fillRange(0, registryKey.length, 0);
      recoveryBytes.fillRange(0, recoveryBytes.length, 0);
      nonce.fillRange(0, nonce.length, 0);
      if (await temp.exists()) await temp.delete();
    }
  }

  /// Returns an unacknowledged key so setup can resume after interruption.
  Future<String?> pendingRecoveryKey() => _pendingKeyStore.read();

  /// Permanently removes the temporary copy after the user confirms an offline copy.
  Future<void> acknowledgeRecoveryKey() => _pendingKeyStore.clear();

  /// Returns the encrypted recovery envelope for inclusion in a future
  /// encrypted app backup. The returned bytes contain no plaintext registry key.
  Future<List<int>> exportRecoveryEnvelope() async {
    final directory = await _directory();
    final file = File(path.join(directory.path, _fileName));
    if (!await file.exists()) {
      throw StateError('No recovery envelope is configured.');
    }
    final bytes = await file.readAsBytes();
    _validateEnvelopeStructure(bytes);
    return List<int>.unmodifiable(bytes);
  }

  /// Confirms that first-time recovery can start without overwriting any
  /// registry key or recovery envelope already present on this installation.
  Future<void> assertNewDeviceInstallTargetIsEmpty() async {
    if (await _keyStore.hasStoredKey()) {
      throw StateError(
        'A registry encryption key already exists. Refusing cross-device overwrite.',
      );
    }
    final directory = await _directory();
    final destination = File(path.join(directory.path, _fileName));
    if (await destination.exists()) {
      throw StateError(
        'A registry recovery envelope already exists. Resolve it explicitly.',
      );
    }
  }

  /// Imports an encrypted recovery envelope from a trusted backup.
  ///
  /// This does not decrypt it or prove that the user's recovery key is correct.
  /// Authentication is performed by [recoverWithKey]. Existing envelopes are
  /// never overwritten automatically.
  Future<void> importRecoveryEnvelope(List<int> bytes) async {
    _validateEnvelopeStructure(bytes);
    final directory = await _directory();
    await directory.create(recursive: true);
    final destination = File(path.join(directory.path, _fileName));
    if (await destination.exists()) {
      throw StateError(
          'A recovery envelope already exists. Resolve it explicitly.');
    }
    final random = Random.secure();
    final token = List<int>.generate(8, (_) => random.nextInt(256));
    final suffix = token.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final temp =
        File(path.join(directory.path, 'registry_recovery.import.$suffix.tmp'));
    try {
      await temp.writeAsBytes(bytes, flush: true);
      // Re-read the staged bytes before atomic rename to detect I/O truncation.
      final staged = await temp.readAsBytes();
      _validateEnvelopeStructure(staged);
      if (await destination.exists()) {
        throw StateError('A recovery envelope already exists.');
      }
      await temp.rename(destination.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  void _validateEnvelopeStructure(List<int> bytes) {
    final expectedLength = _magic.length + 1 + _nonceLength + _macLength + 32;
    if (bytes.length != expectedLength) {
      throw const FormatException('Recovery envelope has an invalid length.');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) {
        throw const FormatException('Recovery envelope header is invalid.');
      }
    }
    if (bytes[_magic.length] != _version) {
      throw const FormatException('Recovery envelope version is unsupported.');
    }
  }

  /// Installs and authenticates a registry recovery envelope on a new
  /// installation. This is intentionally a first-time operation: it refuses
  /// to overwrite an existing secure registry key or recovery envelope.
  ///
  /// If authentication fails, the just-imported envelope is removed. The
  /// registry key is stored only after AES-GCM authentication succeeds.
  Future<void> installAndRecoverOnNewDevice({
    required List<int> envelopeBytes,
    required String recoveryKey,
  }) async {
    if (await _keyStore.hasStoredKey()) {
      throw StateError(
        'A registry encryption key already exists. Refusing cross-device overwrite.',
      );
    }
    final directory = await _directory();
    final destination = File(path.join(directory.path, _fileName));
    if (await destination.exists()) {
      throw StateError(
        'A registry recovery envelope already exists. Resolve it explicitly.',
      );
    }

    await importRecoveryEnvelope(envelopeBytes);
    try {
      await recoverWithKey(recoveryKey);
    } catch (_) {
      if (await destination.exists()) {
        await destination.delete();
      }
      rethrow;
    }
    if (!await _keyStore.hasStoredKey()) {
      throw StateError('Registry recovery key was not persisted.');
    }
  }

  /// Verifies that an incoming recovery envelope is compatible with any
  /// partial installation already present on this device. Existing key or
  /// envelope material is accepted only when it matches the authenticated
  /// incoming recovery material exactly.
  Future<void> verifyInstallOrResumeOnNewDevice({
    required List<int> envelopeBytes,
    required String recoveryKey,
  }) async {
    final recovered = await decryptRecoveryEnvelope(
      envelopeBytes: envelopeBytes,
      recoveryKey: recoveryKey,
    );
    try {
      if (await _keyStore.hasStoredKey()) {
        final stored = List<int>.from(await _keyStore.getOrCreateKey());
        try {
          if (!_sameBytes(stored, recovered)) {
            throw StateError(
              'A different registry encryption key is already installed. Refusing recovery.',
            );
          }
        } finally {
          stored.fillRange(0, stored.length, 0);
        }
      }

      final directory = await _directory();
      final envelopeFile = File(path.join(directory.path, _fileName));
      if (await envelopeFile.exists()) {
        final existing = await envelopeFile.readAsBytes();
        if (!_sameBytes(existing, envelopeBytes)) {
          throw StateError(
            'A different recovery envelope is already installed. Refusing recovery.',
          );
        }
      }
    } finally {
      recovered.fillRange(0, recovered.length, 0);
    }
  }

  /// Idempotently completes a new-device recovery interrupted after either
  /// the recovery envelope or secure registry key was persisted. It never
  /// overwrites mismatching pre-existing material.
  Future<void> installOrResumeOnNewDevice({
    required List<int> envelopeBytes,
    required String recoveryKey,
  }) async {
    await verifyInstallOrResumeOnNewDevice(
      envelopeBytes: envelopeBytes,
      recoveryKey: recoveryKey,
    );
    final recovered = await decryptRecoveryEnvelope(
      envelopeBytes: envelopeBytes,
      recoveryKey: recoveryKey,
    );
    try {
      final directory = await _directory();
      await directory.create(recursive: true);
      final envelopeFile = File(path.join(directory.path, _fileName));
      if (!await envelopeFile.exists()) {
        await importRecoveryEnvelope(envelopeBytes);
      }

      if (!await _keyStore.hasStoredKey()) {
        await _keyStore.storeKey(recovered);
      }

      final persisted = List<int>.from(await _keyStore.getOrCreateKey());
      try {
        if (!_sameBytes(persisted, recovered)) {
          throw StateError(
            'Persisted registry key does not match the recovery envelope.',
          );
        }
      } finally {
        persisted.fillRange(0, persisted.length, 0);
      }
      if (!await envelopeFile.exists() ||
          !_sameBytes(await envelopeFile.readAsBytes(), envelopeBytes)) {
        throw StateError('Recovery envelope installation could not be verified.');
      }
    } finally {
      recovered.fillRange(0, recovered.length, 0);
    }
  }

  bool _sameBytes(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    var difference = 0;
    for (var i = 0; i < left.length; i++) {
      difference |= left[i] ^ right[i];
    }
    return difference == 0;
  }

  /// Authenticates an encrypted recovery envelope without persisting the
  /// recovered registry key. The caller owns the returned mutable 32-byte
  /// buffer and must clear it after its read-only validation operation.
  Future<List<int>> decryptRecoveryEnvelope({
    required List<int> envelopeBytes,
    required String recoveryKey,
  }) async {
    _validateEnvelopeStructure(envelopeBytes);
    final recoveryBytes = _decodeRecoveryKey(recoveryKey);
    final recoverySecret = SecretKey(recoveryBytes);
    final nonceStart = _magic.length + 1;
    final macStart = nonceStart + _nonceLength;
    final cipherStart = macStart + _macLength;
    final nonce = envelopeBytes.sublist(nonceStart, macStart);
    final mac = envelopeBytes.sublist(macStart, cipherStart);
    final ciphertext = envelopeBytes.sublist(cipherStart);
    List<int>? clear;
    try {
      clear = await _cipher.decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
        secretKey: recoverySecret,
        aad: _aad,
      );
      if (clear.length != 32) {
        throw const FormatException(
          'Recovered registry key has an invalid length.',
        );
      }
      return clear;
    } catch (_) {
      clear?.fillRange(0, clear.length, 0);
      rethrow;
    } finally {
      recoverySecret.destroy();
      recoveryBytes.fillRange(0, recoveryBytes.length, 0);
      nonce.fillRange(0, nonce.length, 0);
      mac.fillRange(0, mac.length, 0);
      ciphertext.fillRange(0, ciphertext.length, 0);
    }
  }

  /// Restores the registry key into platform-protected secure storage.
  Future<void> recoverWithKey(String recoveryKey) async {
    final directory = await _directory();
    final file = File(path.join(directory.path, _fileName));
    if (!await file.exists()) {
      throw StateError('Recovery information is not available on this device.');
    }
    final clear = await decryptRecoveryEnvelope(
      envelopeBytes: await file.readAsBytes(),
      recoveryKey: recoveryKey,
    );
    try {
      await _keyStore.storeKey(clear);
    } finally {
      clear.fillRange(0, clear.length, 0);
    }
  }

  List<int> _decodeRecoveryKey(String value) {
    final normalized = value.trim();
    if (normalized.contains('=') || normalized.length != 43) {
      throw const FormatException('Recovery key format is invalid.');
    }
    List<int>? decoded;
    try {
      decoded = base64Url.decode('$normalized=');
      if (decoded.length != 32) {
        throw const FormatException('Recovery key must contain 256 bits.');
      }
      return decoded;
    } on FormatException {
      if (decoded != null) decoded.fillRange(0, decoded.length, 0);
      throw const FormatException('Recovery key format is invalid.');
    }
  }
}
