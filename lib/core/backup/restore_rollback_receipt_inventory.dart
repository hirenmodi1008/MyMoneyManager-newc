import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

class RestoreReceiptFileRecord {
  const RestoreReceiptFileRecord({
    required this.relativePath,
    required this.length,
    required this.sha256,
  });

  final String relativePath;
  final int length;
  final String sha256;
}

class RestoreReceiptInventory {
  const RestoreReceiptInventory({
    required this.fileCount,
    required this.totalBytes,
    required this.records,
  });

  final int fileCount;
  final int totalBytes;
  final List<RestoreReceiptFileRecord> records;
}

/// Computes a deterministic inventory of a preserved receipt directory.
/// Hashes are integrity fingerprints, not authentication by themselves.
/// Receipt AES-GCM authentication with the profile receipt key is still
/// required before any rollback can be committed.
class RestoreRollbackReceiptInventoryBuilder {
  RestoreRollbackReceiptInventoryBuilder({
    this.maximumFileCount = 10000,
    this.maximumDirectoryCount = 10000,
    this.maximumPathDepth = 32,
    this.maximumFileBytes = 15 * 1024 * 1024 + 28,
    this.maximumTotalBytes = 2 * 1024 * 1024 * 1024,
  }) {
    if (maximumFileCount < 1 ||
        maximumDirectoryCount < 0 ||
        maximumPathDepth < 1 ||
        maximumFileBytes < 1 ||
        maximumTotalBytes < 1 ||
        maximumFileBytes > maximumTotalBytes) {
      throw ArgumentError('Rollback receipt inventory limits are invalid.');
    }
  }

  final int maximumFileCount;
  final int maximumDirectoryCount;
  final int maximumPathDepth;
  final int maximumFileBytes;
  final int maximumTotalBytes;
  final _sha256 = Sha256();

  Future<RestoreReceiptInventory> build(Directory directory) async {
    if (FileSystemEntity.typeSync(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw StateError(
          'Rollback receipt directory is missing or is not a real directory.');
    }
    final files = <RestoreReceiptFileRecord>[];
    var totalBytes = 0;
    var directoryCount = 0;
    await for (final entity
        in directory.list(recursive: true, followLinks: false)) {
      if (entity is Link) {
        throw StateError(
            'Symbolic links are not allowed in rollback receipts.');
      }
      if (entity is Directory) {
        directoryCount++;
        if (directoryCount > maximumDirectoryCount) {
          throw StateError(
            'Rollback receipt inventory exceeds the directory-count safety limit.',
          );
        }
        final relativeDirectory = p.relative(entity.path, from: directory.path);
        _validateRelative(relativeDirectory);
        if (relativeDirectory.split(p.separator).length > maximumPathDepth) {
          throw StateError(
              'Rollback receipt directory nesting exceeds the safety limit.');
        }
        continue;
      }
      if (entity is! File) {
        throw StateError('Unsupported filesystem entry in rollback receipts.');
      }
      if (files.length >= maximumFileCount) {
        throw StateError(
            'Rollback receipt inventory exceeds the file-count safety limit.');
      }
      final relative = p.relative(entity.path, from: directory.path);
      _validateRelative(relative);
      if (relative.split(p.separator).length > maximumPathDepth) {
        throw StateError(
            'Rollback receipt file nesting exceeds the safety limit.');
      }
      final advertisedLength = await entity.length();
      if (advertisedLength < 28 || advertisedLength > maximumFileBytes) {
        throw StateError(
            'A rollback receipt exceeds the per-file size safety limit.');
      }
      if (advertisedLength > maximumTotalBytes - totalBytes) {
        throw StateError(
            'Rollback receipt inventory exceeds the total-size safety limit.');
      }

      final sink = _sha256.newHashSink();
      final handle = await entity.open(mode: FileMode.read);
      var actualLength = 0;
      try {
        while (true) {
          final remaining = advertisedLength - actualLength;
          final chunk = await handle
              .read(remaining >= 64 * 1024 ? 64 * 1024 : remaining + 1);
          if (chunk.isEmpty) break;
          actualLength += chunk.length;
          if (actualLength > advertisedLength ||
              actualLength > maximumFileBytes) {
            throw StateError(
                'A rollback receipt changed size during inventory.');
          }
          sink.add(chunk);
        }
      } finally {
        await handle.close();
      }
      if (actualLength != advertisedLength) {
        throw StateError('A rollback receipt changed size during inventory.');
      }
      sink.close();
      final digest = await sink.hash();
      files.add(RestoreReceiptFileRecord(
        relativePath: relative,
        length: actualLength,
        sha256:
            digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      ));
      totalBytes += actualLength;
    }
    files.sort((a, b) => a.relativePath.compareTo(b.relativePath));
    return RestoreReceiptInventory(
      fileCount: files.length,
      totalBytes: totalBytes,
      records: List.unmodifiable(files),
    );
  }

  Future<bool> matches(
    Directory directory,
    RestoreReceiptInventory expected,
  ) async {
    // Snapshot caller-owned collections before the first asynchronous gap.
    // RestoreReceiptFileRecord is immutable, so copying the list is sufficient.
    final expectedSnapshot = RestoreReceiptInventory(
      fileCount: expected.fileCount,
      totalBytes: expected.totalBytes,
      records: List<RestoreReceiptFileRecord>.unmodifiable(expected.records),
    );
    if (!_isCanonicalExpectedInventory(expectedSnapshot)) return false;
    final actual = await build(directory);
    if (actual.fileCount != expectedSnapshot.fileCount ||
        actual.totalBytes != expectedSnapshot.totalBytes ||
        actual.records.length != expectedSnapshot.records.length) {
      return false;
    }
    for (var i = 0; i < actual.records.length; i++) {
      final a = actual.records[i];
      final e = expectedSnapshot.records[i];
      if (a.relativePath != e.relativePath ||
          a.length != e.length ||
          a.sha256 != e.sha256) {
        return false;
      }
    }
    return true;
  }

  bool _isCanonicalExpectedInventory(RestoreReceiptInventory expected) {
    if (expected.fileCount < 0 ||
        expected.fileCount > maximumFileCount ||
        expected.totalBytes < 0 ||
        expected.totalBytes > maximumTotalBytes ||
        expected.records.length != expected.fileCount) {
      return false;
    }

    var summedBytes = 0;
    String? previousPath;
    final seenFilePaths = <String>{};
    for (final record in expected.records) {
      try {
        _validateRelative(record.relativePath);
      } on StateError {
        return false;
      }
      final pathParts = record.relativePath.split(p.separator);
      for (var depth = 1; depth < pathParts.length; depth++) {
        final parentFilePath = pathParts.take(depth).join(p.separator);
        if (seenFilePaths.contains(parentFilePath)) {
          return false;
        }
      }
      if (record.relativePath.split(p.separator).length > maximumPathDepth ||
          record.length < 28 ||
          record.length > maximumFileBytes ||
          record.length > maximumTotalBytes - summedBytes ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(record.sha256) ||
          (previousPath != null &&
              previousPath.compareTo(record.relativePath) >= 0)) {
        return false;
      }
      summedBytes += record.length;
      previousPath = record.relativePath;
      seenFilePaths.add(record.relativePath);
    }
    return summedBytes == expected.totalBytes;
  }

  void _validateRelative(String value) {
    if (value.isEmpty ||
        value.contains('\u0000') ||
        p.isAbsolute(value) ||
        value.contains(r'\') ||
        value.split(p.separator).any(
              (part) => part.isEmpty || part == '.' || part == '..',
            )) {
      throw StateError('Unsafe path found in rollback receipt directory.');
    }
  }
}
