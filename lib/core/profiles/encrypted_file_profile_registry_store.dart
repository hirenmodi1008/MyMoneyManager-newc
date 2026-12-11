import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../../features/profiles/domain/profile.dart';
import '../security/registry_encryption_key_provider.dart';
import 'finance_profile_codec.dart';
import 'profile_registry.dart';

/// AES-256-GCM encrypted registry. Profile names, IDs, timestamps, icons and
/// archive state are stored only inside the authenticated ciphertext.
/// The fixed filename and ciphertext length remain observable metadata.
class EncryptedFileProfileRegistryStore implements ProfileRegistryStore {
  EncryptedFileProfileRegistryStore({
    required RegistryEncryptionKeyProvider keyProvider,
    Directory? directory,
  })  : _keyProvider = keyProvider,
        _directoryOverride = directory;

  final RegistryEncryptionKeyProvider _keyProvider;
  final Directory? _directoryOverride;
  static const _fileName = 'profile_registry.mmr';
  static const _magic = <int>[0x4d, 0x4d, 0x50, 0x52]; // MMPR
  static const _version = 1;
  static const _nonceLength = 12;
  static const _macLength = 16;
  static const _aad = <int>[..._magic, _version];
  final AesGcm _cipher = AesGcm.with256bits();
  Future<void> _writeTail = Future<void>.value();

  Future<Directory> _directory() async =>
      _directoryOverride ?? await getApplicationSupportDirectory();

  File _registryFile(Directory directory) =>
      File(path.join(directory.path, _fileName));

  @override
  Future<List<FinanceProfile>> readAll() async {
    final directory = await _directory();
    final file = _registryFile(directory);
    if (!await file.exists()) return const [];
    return _decodeSnapshot(await file.readAsBytes());
  }

  Future<List<FinanceProfile>> _decodeSnapshot(
    List<int> bytes, {
    bool requireExistingKey = false,
    List<int>? keyBytesOverride,
  }) async {
    if (bytes.length < _magic.length + 1 + _nonceLength + _macLength) {
      throw const FormatException('Encrypted profile registry is truncated.');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i])
        throw const FormatException('Unknown registry format.');
    }
    if (bytes[_magic.length] != _version) {
      throw const FormatException('Unsupported profile registry version.');
    }
    final nonceStart = _magic.length + 1;
    final macStart = nonceStart + _nonceLength;
    final cipherStart = macStart + _macLength;
    final nonce = bytes.sublist(nonceStart, macStart);
    final mac = bytes.sublist(macStart, cipherStart);
    final ciphertext = bytes.sublist(cipherStart);
    if (keyBytesOverride != null && keyBytesOverride.length != 32) {
      throw StateError('Registry key must be 256 bits.');
    }
    if (requireExistingKey && keyBytesOverride == null) {
      final provider = _keyProvider;
      if (provider is! WritableRegistryEncryptionKeyProvider ||
          !await provider.hasStoredKey()) {
        throw StateError(
          'Registry encryption key must be recovered before importing a snapshot.',
        );
      }
    }
    final keyBytes = keyBytesOverride ?? await _keyProvider.getOrCreateKey();
    if (keyBytes.length != 32)
      throw StateError('Registry key must be 256 bits.');
    final clear = await _cipher.decrypt(
      SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
      secretKey: SecretKey(keyBytes),
      aad: _aad,
    );
    final decoded = jsonDecode(utf8.decode(clear));
    if (decoded is! Map<String, Object?> ||
        decoded['schemaVersion'] != 1 ||
        decoded['profiles'] is! List) {
      throw const FormatException('Invalid profile registry payload.');
    }
    final profiles = (decoded['profiles'] as List)
        .map(decodeFinanceProfile)
        .toList(growable: false);
    final ids = profiles.map((profile) => profile.id).toSet();
    if (ids.length != profiles.length)
      throw const FormatException('Duplicate profile identifiers.');
    return List.unmodifiable(profiles);
  }

  /// Installs an authenticated encrypted registry snapshot on a clean device.
  ///
  /// The registry key must already have been recovered into secure storage.
  /// Existing registry files are never overwritten. The snapshot is decrypted
  /// and structurally validated before it is written, then validated again
  /// from the staged file before an atomic rename.
  Future<void> importEncryptedSnapshot(List<int> bytes) {
    final completer = _QueuedWrite();
    _writeTail = _writeTail.then((_) async {
      try {
        await _importEncryptedSnapshot(bytes);
        completer.complete();
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<void> _importEncryptedSnapshot(List<int> bytes) async {
    final directory = await _directory();
    await directory.create(recursive: true);
    final destination = _registryFile(directory);
    if (await destination.exists()) {
      throw StateError(
        'A profile registry already exists. Refusing snapshot overwrite.',
      );
    }

    await _decodeSnapshot(bytes, requireExistingKey: true);
    final random = Random.secure();
    final token = List<int>.generate(8, (_) => random.nextInt(256));
    final suffix = token.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final temporary =
        File(path.join(directory.path, 'registry.import.$suffix.tmp'));
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      final stagedBytes = await temporary.readAsBytes();
      await _decodeSnapshot(stagedBytes, requireExistingKey: true);
      if (await destination.exists()) {
        throw StateError(
          'A profile registry already exists. Refusing snapshot overwrite.',
        );
      }
      await temporary.rename(destination.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  /// Exports an encrypted snapshot containing only [profileId].
  ///
  /// Profile backups contain one profile database, so including the complete
  /// registry would advertise unrelated profiles whose databases are absent
  /// from that backup. This scoped snapshot preserves only the matching
  /// profile metadata and remains encrypted with the device registry key.
  Future<List<int>> exportProfileEncryptedSnapshot(String profileId) async {
    if (profileId.trim().isEmpty) {
      throw ArgumentError.value(
          profileId, 'profileId', 'Profile ID is required.');
    }
    final profiles = await readAll();
    final matches =
        profiles.where((profile) => profile.id == profileId).toList();
    if (matches.length != 1) {
      throw StateError(
          'The requested profile does not exist exactly once in the registry.');
    }
    final keyBytes = await _keyProvider.getOrCreateKey();
    if (keyBytes.length != 32)
      throw StateError('Registry key must be 256 bits.');
    final random = Random.secure();
    final nonce = List<int>.generate(_nonceLength, (_) => random.nextInt(256));
    final payload = utf8.encode(jsonEncode({
      'schemaVersion': 1,
      'profiles': matches.map(encodeFinanceProfile).toList(growable: false),
    }));
    final box = await _cipher.encrypt(
      payload,
      secretKey: SecretKey(keyBytes),
      nonce: nonce,
      aad: _aad,
    );
    return List<int>.unmodifiable([
      ..._aad,
      ...box.nonce,
      ...box.mac.bytes,
      ...box.cipherText,
    ]);
  }


  /// Serializes new-device snapshot installation across app processes.
  ///
  /// The advisory OS file lock is released automatically if a process exits,
  /// including after a crash. The lock file is intentionally retained.
  static final Map<String, Future<void>> _snapshotInstallationTails = {};

  Future<T> withSnapshotInstallationLock<T>(
    Future<T> Function() operation,
  ) async {
    final directory = await _directory();
    await directory.create(recursive: true);
    final lockPath =
        path.absolute(path.join(directory.path, 'registry.install.lock'));

    // POSIX record locks are process-associated on some supported hosts.
    // Distinct file handles in one process can therefore appear to hold the
    // same lock concurrently. Queue same-process callers before taking the
    // OS lock, which continues to serialize independent app processes.
    final previous = _snapshotInstallationTails[lockPath] ??
        Future<void>.value();
    final release = Completer<void>();
    final tail = previous.then((_) => release.future);
    _snapshotInstallationTails[lockPath] = tail;
    await previous;

    final lockFile = File(lockPath);
    RandomAccessFile? handle;
    try {
      handle = await lockFile.open(mode: FileMode.append);
      await handle.lock(FileLock.exclusive);
      return await operation();
    } finally {
      try {
        if (handle != null) {
          try {
            await handle.unlock();
          } finally {
            await handle.close();
          }
        }
      } finally {
        // Never strand queued callers, even if unlock/close itself fails.
        release.complete();
        if (identical(_snapshotInstallationTails[lockPath], tail)) {
          _snapshotInstallationTails.remove(lockPath);
        }
      }
    }
  }

  /// Returns true only when the on-disk encrypted registry is byte-for-byte
  /// identical to the supplied snapshot. This supports safe retry after a
  /// completed install without treating unrelated local data as success.
  Future<bool> isEncryptedSnapshotIdentical(List<int> bytes) async {
    final directory = await _directory();
    final file = _registryFile(directory);
    if (!await file.exists()) return false;
    final existing = await file.readAsBytes();
    if (existing.length != bytes.length) return false;
    var difference = 0;
    for (var i = 0; i < existing.length; i++) {
      difference |= existing[i] ^ bytes[i];
    }
    return difference == 0;
  }

  /// Reports whether a registry snapshot already exists without creating a
  /// registry key or changing local state.
  Future<bool> hasEncryptedSnapshot() async {
    final directory = await _directory();
    return _registryFile(directory).exists();
  }

  /// Authenticates a profile-scoped snapshot using a recovered key held only
  /// in memory. This enables new-device preflight before secure storage or the
  /// registry file is modified.
  Future<void> verifyProfileEncryptedSnapshotWithKey(
    List<int> bytes, {
    required List<int> registryKeyBytes,
    required String expectedProfileId,
  }) async {
    if (registryKeyBytes.length != 32) {
      throw ArgumentError('Registry key must be 256 bits.');
    }
    final profiles = await _decodeSnapshot(
      bytes,
      keyBytesOverride: registryKeyBytes,
    );
    if (profiles.length != 1 || profiles.single.id != expectedProfileId) {
      throw StateError(
        'Encrypted profile snapshot does not match the expected profile.',
      );
    }
  }

  /// Authenticates a profile-scoped snapshot and confirms its sole profile ID.
  /// The registry key must already be present; this method never creates it.
  Future<void> verifyProfileEncryptedSnapshot(
    List<int> bytes, {
    required String expectedProfileId,
  }) async {
    final profiles = await _decodeSnapshot(bytes, requireExistingKey: true);
    if (profiles.length != 1 || profiles.single.id != expectedProfileId) {
      throw StateError(
        'Encrypted profile snapshot does not match the expected profile.',
      );
    }
  }

  /// Exports the complete encrypted registry snapshot for an app-level
  /// migration backup. The current snapshot is authenticated by decrypting it
  /// through [readAll] before its ciphertext bytes are returned.
  ///
  /// This contains metadata for every profile, including archived profiles.
  /// Callers must place it only inside an authenticated encrypted backup.
  Future<List<int>> exportEncryptedSnapshot() async {
    await readAll();
    final directory = await _directory();
    final file = _registryFile(directory);
    if (!await file.exists()) {
      throw StateError('Profile registry has not been initialized.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length < _magic.length + 1 + _nonceLength + _macLength + 1) {
      throw const FormatException('Encrypted profile registry is truncated.');
    }
    return List<int>.unmodifiable(bytes);
  }

  @override
  Future<void> writeAll(List<FinanceProfile> profiles) {
    final completer = _QueuedWrite();
    _writeTail = _writeTail.then((_) async {
      try {
        await _writeEncrypted(profiles);
        completer.complete();
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<void> _writeEncrypted(List<FinanceProfile> profiles) async {
    final ids = profiles.map((profile) => profile.id).toSet();
    if (ids.length != profiles.length)
      throw ArgumentError('Duplicate profile identifiers.');
    final keyBytes = await _keyProvider.getOrCreateKey();
    if (keyBytes.length != 32)
      throw StateError('Registry key must be 256 bits.');
    final random = Random.secure();
    final nonce = List<int>.generate(_nonceLength, (_) => random.nextInt(256));
    final payload = utf8.encode(jsonEncode({
      'schemaVersion': 1,
      'profiles': profiles.map(encodeFinanceProfile).toList(growable: false),
    }));
    final box = await _cipher.encrypt(payload,
        secretKey: SecretKey(keyBytes), nonce: nonce, aad: _aad);
    final output = <int>[
      ..._aad,
      ...box.nonce,
      ...box.mac.bytes,
      ...box.cipherText
    ];

    final directory = await _directory();
    await directory.create(recursive: true);
    final destination = _registryFile(directory);
    final token = List<int>.generate(8, (_) => random.nextInt(256));
    final suffix = token.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final temporary = File(path.join(directory.path, 'registry.$suffix.tmp'));
    final previous = File(path.join(directory.path, 'registry.$suffix.bak'));
    var movedPrevious = false;
    try {
      await temporary.writeAsBytes(output, flush: true);
      if (await destination.exists()) {
        await destination.rename(previous.path);
        movedPrevious = true;
      }
      await temporary.rename(destination.path);
      if (movedPrevious && await previous.exists()) await previous.delete();
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      if (movedPrevious && await previous.exists()) {
        if (await destination.exists()) await destination.delete();
        await previous.rename(destination.path);
      }
      rethrow;
    }
  }
}

class _QueuedWrite {
  final _completer = Completer<void>();
  Future<void> get future => _completer.future;
  void complete() => _completer.complete();
  void completeError(Object error, StackTrace stack) =>
      _completer.completeError(error, stack);
}
