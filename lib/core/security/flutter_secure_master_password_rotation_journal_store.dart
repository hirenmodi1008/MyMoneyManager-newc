import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'master_password_rotation_service.dart';

/// Stores a rotation journal as bounded-size secure-storage values.
///
/// The manifest is written last, so readers only observe a complete journal.
/// Journal payload values are encrypted envelopes and credential verifier
/// records; plaintext database keys and passwords are never stored here.
class FlutterSecureMasterPasswordRotationJournalStore
    implements MasterPasswordRotationJournalStore {
  FlutterSecureMasterPasswordRotationJournalStore({
    FlutterSecureStorage? storage,
    Random? random,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _random = random ?? Random.secure();

  final FlutterSecureStorage _storage;
  final Random _random;

  static const _manifestKey =
      'mmm.security.master_password_rotation_journal.v2.manifest';
  static const _legacyKey = 'mmm.security.master_password_rotation_journal.v1';
  static const _chunkPrefix =
      'mmm.security.master_password_rotation_journal.v2.chunk.';
  static const _chunkCharacters = 2000;
  static const _maxChunks = 10000;

  @override
  Future<String?> read() async {
    final manifestValue = await _storage.read(key: _manifestKey);
    if (manifestValue == null) {
      // Preserve recovery compatibility with journals written by v1.
      return _storage.read(key: _legacyKey);
    }

    final manifest = _decodeManifest(manifestValue);
    final buffer = StringBuffer();
    for (var i = 0; i < manifest.count; i++) {
      final chunk = await _storage.read(key: _chunkKey(manifest.id, i));
      if (chunk == null) {
        throw const FormatException('Password rotation journal is incomplete.');
      }
      final isLast = i == manifest.count - 1;
      if (chunk.isEmpty ||
          (!isLast && chunk.length != _chunkCharacters) ||
          (isLast && chunk.length > _chunkCharacters)) {
        throw const FormatException(
            'Password rotation journal chunk is invalid.');
      }
      buffer.write(chunk);
    }
    return buffer.toString();
  }

  @override
  Future<void> write(String encoded) async {
    if (await read() != null) {
      throw StateError(
          'Delete or recover the existing rotation journal first.');
    }
    if (encoded.isEmpty) {
      throw ArgumentError.value(
          encoded, 'encoded', 'Journal must not be empty.');
    }

    final chunks = <String>[];
    for (var offset = 0; offset < encoded.length; offset += _chunkCharacters) {
      final end = min(offset + _chunkCharacters, encoded.length);
      chunks.add(encoded.substring(offset, end));
    }
    if (chunks.length > _maxChunks) {
      throw StateError('Password rotation journal exceeds the supported size.');
    }

    // Clean up abandoned chunks from an interrupted earlier write. The
    // manifest remains the commit marker and is never removed before the new
    // chunks are safely stored.
    await _deleteChunkKeys();

    final id = _newId();
    for (var i = 0; i < chunks.length; i++) {
      await _storage.write(key: _chunkKey(id, i), value: chunks[i]);
    }

    final manifest = jsonEncode(<String, Object>{
      'v': 2,
      'id': id,
      'count': chunks.length,
    });
    await _storage.write(key: _manifestKey, value: manifest);
    await _storage.delete(key: _legacyKey);
  }

  @override
  Future<void> delete() async {
    await _storage.delete(key: _manifestKey);
    await _storage.delete(key: _legacyKey);
    await _deleteChunkKeys();
  }

  Future<void> _deleteChunkKeys() async {
    final values = await _storage.readAll();
    for (final key in values.keys) {
      if (key.startsWith(_chunkPrefix)) {
        await _storage.delete(key: key);
      }
    }
  }

  String _newId() => List<int>.generate(16, (_) => _random.nextInt(256))
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();

  String _chunkKey(String id, int index) => '$_chunkPrefix$id.$index';

  _JournalManifest _decodeManifest(String value) {
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic> ||
        decoded['v'] != 2 ||
        decoded['id'] is! String ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(decoded['id'] as String) ||
        decoded['count'] is! int ||
        (decoded['count'] as int) < 1 ||
        (decoded['count'] as int) > _maxChunks) {
      throw const FormatException(
          'Invalid password rotation journal manifest.');
    }
    return _JournalManifest(decoded['id'] as String, decoded['count'] as int);
  }
}

class _JournalManifest {
  const _JournalManifest(this.id, this.count);

  final String id;
  final int count;
}
