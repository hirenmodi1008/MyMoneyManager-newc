import 'dart:convert';
import 'dart:io';

import 'exclusive_file_writer.dart';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import 'restore_generated_name_validator.dart';
import 'restore_compensation_live_generation_preservation_executor.dart';
import 'restore_compensation_transaction_preflight.dart';
import 'restore_rollback_crypto_authenticator.dart';

class PreservedArtifactAuthenticationReport {
  const PreservedArtifactAuthenticationReport({
    required this.verified,
    required this.profileId,
    required this.transactionFileName,
    required this.databaseSha256,
    required this.databaseLength,
    required this.receiptsBundleSha256,
    required this.receiptsBundleLength,
    required this.extractedReceiptDirectoryPath,
    required this.receiptFileCount,
    required this.receiptTotalBytes,
    required this.receiptManifestSha256,
    required this.authenticatedAttachmentCount,
    required this.authenticatedReceiptCount,
    required this.summary,
  });

  final bool verified;
  final String profileId;
  final String transactionFileName;
  final String databaseSha256;
  final int databaseLength;
  final String receiptsBundleSha256;
  final int receiptsBundleLength;
  final String extractedReceiptDirectoryPath;
  final int receiptFileCount;
  final int receiptTotalBytes;
  final String receiptManifestSha256;
  final int authenticatedAttachmentCount;
  final int authenticatedReceiptCount;
  final String summary;
}

/// Parses and authenticates the staged live-generation preservation artifacts.
///
/// The archive parser is bounded and rejects malformed/trailing data, unsafe
/// relative paths, duplicate entries, and any attempt to escape the dedicated
/// extraction directory. It does not alter the preserved bundle or database.
class RestoreCompensationPreservedArtifactAuthenticator {
  RestoreCompensationPreservedArtifactAuthenticator({
    RestoreRollbackCryptoAuthenticator? cryptoAuthenticator,
  }) : _cryptoAuthenticator =
            cryptoAuthenticator ?? RestoreRollbackCryptoAuthenticator();

  final RestoreRollbackCryptoAuthenticator _cryptoAuthenticator;

  static const _magic = 'MMMRCPT1';
  static const _maximumEntries = 10000;
  static const _maximumTotalBytes = 2 * 1024 * 1024 * 1024;
  static const _maximumPathBytes = 4096;

  Future<PreservedArtifactAuthenticationReport> authenticate({
    required PreservedLiveGenerationArtifacts artifacts,
    required Directory extractionParent,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async {
    if (databaseKey.length != 32 ||
        receiptKey.length != 32 ||
        artifacts.profileId.isEmpty ||
        !RestoreGeneratedNameValidator.isTransactionJournalFileName(
          artifacts.transactionFileName,
          maximumStemLength: 128,
        ) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(artifacts.databaseSha256) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(artifacts.receiptsBundleSha256) ||
        artifacts.databaseLength <= 0 ||
        artifacts.receiptsBundleLength < 12 ||
        artifacts.receiptFileCount < 0 ||
        artifacts.receiptTotalBytes < 0) {
      throw ArgumentError(
          'Preserved artifact identity or expected hashes are invalid.');
    }

    final parentType = await FileSystemEntity.type(
      extractionParent.path,
      followLinks: false,
    );
    if (parentType != FileSystemEntityType.directory) {
      throw StateError(
          'Receipt extraction parent must be an existing real directory.');
    }
    final database = File(artifacts.databasePath);
    final bundle = File(artifacts.receiptsBundlePath);
    await _requireRegularFile(database);
    await _requireRegularFile(bundle);

    final initialDbLength = await database.length();
    final initialDbDigest = await _sha256File(database);
    final initialBundleLength = await bundle.length();
    final initialBundleDigest = await _sha256File(bundle);
    if (initialDbLength != artifacts.databaseLength ||
        initialDbDigest != artifacts.databaseSha256 ||
        initialBundleLength != artifacts.receiptsBundleLength ||
        initialBundleDigest != artifacts.receiptsBundleSha256) {
      throw StateError(
          'Preserved staging artifact hash or size does not match its preservation receipt.');
    }

    final folderName = artifacts.transactionFileName
        .replaceFirst('.txn.jsonl', '_authenticated_receipts');
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(folderName)) {
      throw StateError(
          'Transaction filename cannot produce a safe extraction directory.');
    }
    final extractionDirectory = Directory(
      p.join(extractionParent.absolute.path, folderName),
    );
    if (await FileSystemEntity.type(
          extractionDirectory.path,
          followLinks: false,
        ) !=
        FileSystemEntityType.notFound) {
      throw StateError(
          'Receipt extraction directory already exists. Preserve it and request manual review.');
    }
    await extractionDirectory.create(recursive: false);

    final parsed = await _extractReceiptBundle(
      bundle: bundle,
      destination: extractionDirectory,
    );
    if (parsed.fileCount != artifacts.receiptFileCount ||
        parsed.totalBytes != artifacts.receiptTotalBytes) {
      throw StateError(
          'Receipt bundle contents do not match the preservation receipt.');
    }

    final extractedFingerprint = await _fingerprintReceiptDirectory(
      extractionDirectory,
    );
    if (extractedFingerprint.receiptFileCount != artifacts.receiptFileCount ||
        extractedFingerprint.receiptTotalBytes != artifacts.receiptTotalBytes) {
      throw StateError(
          'Extracted receipt tree count or size does not match the preserved receipt.');
    }

    final crypto = await _cryptoAuthenticator.authenticate(
      expectedProfileId: ProfileId(artifacts.profileId),
      rollbackDatabasePath: database.path,
      rollbackReceiptDirectoryPath: extractionDirectory.path,
      databaseKey: databaseKey,
      receiptKey: receiptKey,
    );
    if (!crypto.fullyAuthenticated ||
        crypto.profileId.value != artifacts.profileId) {
      throw StateError(
          'Preserved database and encrypted receipts failed cryptographic authentication.');
    }

    final finalDbLength = await database.length();
    final finalDbDigest = await _sha256File(database);
    final finalBundleLength = await bundle.length();
    final finalBundleDigest = await _sha256File(bundle);
    final finalReceiptFingerprint = await _fingerprintReceiptDirectory(
      extractionDirectory,
    );
    if (finalDbLength != initialDbLength ||
        finalDbDigest != initialDbDigest ||
        finalBundleLength != initialBundleLength ||
        finalBundleDigest != initialBundleDigest ||
        !_sameFingerprint(extractedFingerprint, finalReceiptFingerprint)) {
      throw StateError(
          'A preserved artifact changed during cryptographic authentication.');
    }

    return PreservedArtifactAuthenticationReport(
      verified: true,
      profileId: artifacts.profileId,
      transactionFileName: artifacts.transactionFileName,
      databaseSha256: finalDbDigest,
      databaseLength: finalDbLength,
      receiptsBundleSha256: finalBundleDigest,
      receiptsBundleLength: finalBundleLength,
      extractedReceiptDirectoryPath: extractionDirectory.path,
      receiptFileCount: finalReceiptFingerprint.receiptFileCount,
      receiptTotalBytes: finalReceiptFingerprint.receiptTotalBytes,
      receiptManifestSha256: finalReceiptFingerprint.receiptManifestSha256,
      authenticatedAttachmentCount: crypto.attachmentCount,
      authenticatedReceiptCount: crypto.authenticatedReceiptCount,
      summary:
          'The preserved SQLCipher database passed integrity, foreign-key, and profile checks. Every receipt referenced by its attachment records passed AES-GCM authentication. The staged database, bundle, and extracted receipt tree remained unchanged during verification. No canonical data was modified.',
    );
  }

  Future<_ParsedReceiptBundle> _extractReceiptBundle({
    required File bundle,
    required Directory destination,
  }) async {
    final input = await bundle.open(mode: FileMode.read);
    var totalBytes = 0;
    var count = 0;
    final seen = <String>{};
    try {
      final magic = await _readExact(input, 8);
      if (utf8.decode(magic, allowMalformed: false) != _magic) {
        throw const FormatException(
            'Receipt bundle magic or version is invalid.');
      }
      final countBytes = await _readExact(input, 4);
      final expectedCount = ByteData.sublistView(Uint8List.fromList(countBytes))
          .getUint32(0, Endian.big);
      if (expectedCount > _maximumEntries) {
        throw const FormatException(
            'Receipt bundle entry count exceeds safety limits.');
      }

      for (var index = 0; index < expectedCount; index++) {
        final pathLengthBytes = await _readExact(input, 4);
        final pathLength = ByteData.sublistView(
          Uint8List.fromList(pathLengthBytes),
        ).getUint32(0, Endian.big);
        final fileLengthBytes = await _readExact(input, 8);
        final fileLength = ByteData.sublistView(
          Uint8List.fromList(fileLengthBytes),
        ).getUint64(0, Endian.big);
        if (pathLength == 0 ||
            pathLength > _maximumPathBytes ||
            fileLength > _maximumTotalBytes ||
            totalBytes + fileLength > _maximumTotalBytes) {
          throw const FormatException(
              'Receipt bundle entry exceeds safety limits.');
        }
        final pathBytes = await _readExact(input, pathLength);
        final relative = utf8.decode(pathBytes, allowMalformed: false);
        _validateRelativePath(relative);
        if (!seen.add(relative)) {
          throw const FormatException(
              'Receipt bundle contains a duplicate path.');
        }

        final target = _safeTarget(destination, relative);
        await _createSafeParentDirectories(destination, target.parent);
        if (await FileSystemEntity.type(target.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
          throw const FormatException('Receipt bundle target already exists.');
        }
        final output = await openExclusiveFileForWrite(target);
        try {
          var remaining = fileLength;
          while (remaining > 0) {
            final chunkLength = remaining > 64 * 1024 ? 64 * 1024 : remaining;
            final chunk = await _readExact(input, chunkLength);
            await output.writeFrom(chunk);
            remaining -= chunkLength;
          }
          await output.flush();
        } finally {
          await output.close();
        }
        totalBytes += fileLength;
        count++;
      }

      final trailing = await input.read(1);
      if (trailing.isNotEmpty) {
        throw const FormatException('Receipt bundle contains trailing bytes.');
      }
    } finally {
      await input.close();
    }
    return _ParsedReceiptBundle(fileCount: count, totalBytes: totalBytes);
  }

  Future<List<int>> _readExact(RandomAccessFile input, int count) async {
    final bytes = await input.read(count);
    if (bytes.length != count) {
      throw const FormatException(
          'Receipt bundle ended before an entry was complete.');
    }
    return bytes;
  }

  void _validateRelativePath(String value) {
    if (value.isEmpty ||
        p.isAbsolute(value) ||
        value.contains(r'\') ||
        value.contains('\u0000') ||
        value.split(p.separator).any(
              (part) => part.isEmpty || part == '.' || part == '..',
            )) {
      throw const FormatException(
          'Receipt bundle contains an unsafe relative path.');
    }
  }

  File _safeTarget(Directory root, String relative) {
    final target = p.normalize(p.join(root.path, relative));
    if (target == root.path || !p.isWithin(root.path, target)) {
      throw const FormatException(
          'Receipt bundle path escapes extraction directory.');
    }
    return File(target);
  }

  Future<void> _createSafeParentDirectories(
    Directory root,
    Directory parent,
  ) async {
    final relative = p.relative(parent.path, from: root.path);
    var current = root.path;
    if (relative == '.') return;
    for (final part in relative.split(p.separator)) {
      if (part.isEmpty || part == '.' || part == '..') {
        throw const FormatException('Unsafe receipt parent directory.');
      }
      current = p.join(current, part);
      final type = await FileSystemEntity.type(current, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        await Directory(current).create(recursive: false);
      } else if (type != FileSystemEntityType.directory) {
        throw const FormatException(
            'Receipt bundle parent is not a real directory.');
      }
    }
  }

  Future<CompensationArtifactFingerprint> _fingerprintReceiptDirectory(
    Directory root,
  ) async {
    final files = <File>[];
    final pending = <Directory>[root];
    var total = 0;
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      await for (final entity in current.list(followLinks: false)) {
        final type =
            await FileSystemEntity.type(entity.path, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          pending.add(Directory(entity.path));
        } else if (type == FileSystemEntityType.file) {
          final file = File(entity.path);
          files.add(file);
          total += await file.length();
          if (files.length > _maximumEntries || total > _maximumTotalBytes) {
            throw StateError('Extracted receipt tree exceeds safety limits.');
          }
        } else {
          throw StateError(
              'Extracted receipt tree contains a linked or special entry.');
        }
      }
    }
    files.sort((a, b) => p
        .relative(a.path, from: root.path)
        .compareTo(p.relative(b.path, from: root.path)));
    final sink = Sha256().newHashSink();
    for (final file in files) {
      final relative = p.relative(file.path, from: root.path);
      final length = await file.length();
      final digest = await _sha256File(file);
      sink.add(utf8.encode('$relative\u0000$length\u0000$digest\n'));
    }
    sink.close();
    final hash = await sink.hash();
    return CompensationArtifactFingerprint(
      databasePath: '',
      databaseLength: 0,
      databaseSha256: '',
      receiptDirectoryPath: root.path,
      receiptFileCount: files.length,
      receiptTotalBytes: total,
      receiptManifestSha256: _hex(hash.bytes),
    );
  }

  bool _sameFingerprint(
    CompensationArtifactFingerprint a,
    CompensationArtifactFingerprint b,
  ) =>
      a.receiptDirectoryPath == b.receiptDirectoryPath &&
      a.receiptFileCount == b.receiptFileCount &&
      a.receiptTotalBytes == b.receiptTotalBytes &&
      a.receiptManifestSha256 == b.receiptManifestSha256;

  Future<void> _requireRegularFile(File file) async {
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw StateError('Preserved artifact must be a regular file.');
    }
  }

  Future<String> _sha256File(File file) async {
    final sink = Sha256().newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    return _hex((await sink.hash()).bytes);
  }

  String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}

class _ParsedReceiptBundle {
  const _ParsedReceiptBundle({
    required this.fileCount,
    required this.totalBytes,
  });

  final int fileCount;
  final int totalBytes;
}
