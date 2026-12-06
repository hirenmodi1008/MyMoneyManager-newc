import 'dart:convert';
import 'dart:io';

import 'exclusive_file_writer.dart';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_selected_receipts_installation_transaction_preparation.dart';

/// Result of extracting the authenticated receipt archive into a new,
/// isolated private staging directory. This is not the canonical receipt path.
class SelectedReceiptsArchiveExtractionReport {
  const SelectedReceiptsArchiveExtractionReport({
    required this.profileId,
    required this.transactionFileName,
    required this.extractionDirectoryPath,
    required this.receiptFileCount,
    required this.receiptTotalBytes,
    required this.receiptManifestSha256,
    required this.sourceArchiveSha256,
    required this.sourceArchiveLength,
    required this.extractionDigest,
    required this.verified,
  });

  final String profileId;
  final String transactionFileName;
  final String extractionDirectoryPath;
  final int receiptFileCount;
  final int receiptTotalBytes;
  final String receiptManifestSha256;
  final String sourceArchiveSha256;
  final int sourceArchiveLength;
  final String extractionDigest;
  final bool verified;

  bool get isPrivateStagingOnly => true;
  bool get canInstallCanonicalReceipts => false;
  bool get canReplaceCanonicalReceiptDirectory => false;
  bool get canInstallDatabase => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Extracts `MMMRCPT1` into a fresh child directory beneath the already
/// verified private staging root. Every output is created exclusively.
/// No canonical profile directory is read or modified.
///
/// Note: Dart's portable filesystem API does not provide directory fsync.
/// Files are flushed, but power-loss durability of the extracted tree is not
/// asserted by this adapter.
class RestoreCompensationSelectedReceiptsArchiveExtractionStager {
  static const _magic = 'MMMRCPT1';
  static const _maximumEntries = 10000;
  static const _maximumTotalBytes = 2 * 1024 * 1024 * 1024;
  static const _maximumPathBytes = 4096;

  final Sha256 _sha256 = Sha256();

  Future<SelectedReceiptsArchiveExtractionReport> extractToPrivateStaging({
    required SelectedReceiptsInstallationTransactionPreparation preparation,
    required String stagingToken,
  }) async {
    if (!preparation.preparationOnly ||
        preparation.canReplaceCanonicalReceiptDirectory ||
        preparation.canInstallDatabase ||
        preparation.canAppendJournal ||
        preparation.canRollback ||
        preparation.canUnlockProfile ||
        preparation.canDeleteArtifacts ||
        preparation.expectedArchiveFormat != _magic ||
        !_isSha256(preparation.preparationDigest) ||
        !_isSha256(preparation.stagedArchiveSha256) ||
        !_isSha256(preparation.authorizationSha256) ||
        !_isSha256(preparation.preflightEvidenceSha256) ||
        !_isSha256(preparation.journalIntentSha256) ||
        !RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(stagingToken) ||
        preparation.expectedArchiveEntryCount < 0 ||
        preparation.expectedArchiveEntryCount > _maximumEntries ||
        preparation.expectedArchiveTotalBytes < 0 ||
        preparation.expectedArchiveTotalBytes > _maximumTotalBytes) {
      throw ArgumentError(
          'Receipts extraction preparation or staging token is invalid.');
    }

    final preparationCanonical = [
      preparation.profileId,
      preparation.transactionFileName,
      preparation.transactionPlanSha256,
      preparation.authorizationSha256,
      preparation.preflightEvidenceSha256,
      preparation.journalIntentSha256,
      p.normalize(p.absolute(preparation.stagedArchivePath)),
      preparation.stagedArchiveLength.toString(),
      preparation.stagedArchiveSha256,
      preparation.expectedArchiveFormat,
      preparation.expectedArchiveEntryCount.toString(),
      preparation.expectedArchiveTotalBytes.toString(),
      p.normalize(p.absolute(preparation.canonicalReceiptDirectoryPath)),
      p.normalize(p.absolute(preparation.stagingDirectoryPath)),
    ].join('\n');
    if (await _digest(preparationCanonical) != preparation.preparationDigest) {
      throw StateError('Receipt extraction preparation digest is invalid.');
    }

    final root = p.normalize(p.absolute(preparation.stagingDirectoryPath));
    final archivePath = p.normalize(p.absolute(preparation.stagedArchivePath));
    final canonical =
        p.normalize(p.absolute(preparation.canonicalReceiptDirectoryPath));
    if (p.dirname(archivePath) != root ||
        _overlaps(root, canonical) ||
        _overlaps(archivePath, canonical) ||
        await FileSystemEntity.type(root, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(archivePath, followLinks: false) !=
            FileSystemEntityType.file) {
      throw StateError('Private staging root or archive path is unsafe.');
    }

    final archive = File(archivePath);
    final archiveFacts = await _fileFacts(archive);
    if (archiveFacts.$1 != preparation.stagedArchiveLength ||
        archiveFacts.$2 != preparation.stagedArchiveSha256) {
      throw StateError(
          'Receipt archive changed after transaction preparation.');
    }

    final directoryName = '${stagingToken}_receipts_extracted';
    final extractionPath = p.join(root, directoryName);
    if (await FileSystemEntity.type(extractionPath, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw StateError(
          'Receipt extraction staging directory already exists. Preserve it for review.');
    }

    final destination = Directory(extractionPath);
    await destination.create(recursive: false);
    final parsed = await _extractArchive(
      archive: archive,
      destination: destination,
      expectedEntries: preparation.expectedArchiveEntryCount,
      expectedTotalBytes: preparation.expectedArchiveTotalBytes,
    );
    final manifest = await _manifest(destination);
    if (manifest.$1 != preparation.expectedArchiveEntryCount ||
        manifest.$2 != preparation.expectedArchiveTotalBytes ||
        parsed.$1 != manifest.$1 ||
        parsed.$2 != manifest.$2) {
      throw StateError(
          'Extracted receipt tree differs from the prepared archive inventory.');
    }

    final afterArchive = await _fileFacts(archive);
    if (afterArchive != archiveFacts) {
      throw StateError('Source receipt archive changed during extraction.');
    }

    final canonicalEvidence = [
      preparation.profileId,
      preparation.transactionFileName,
      extractionPath,
      manifest.$1.toString(),
      manifest.$2.toString(),
      manifest.$3,
      archiveFacts.$2,
      archiveFacts.$1.toString(),
      preparation.preparationDigest,
    ].join('\n');
    return SelectedReceiptsArchiveExtractionReport(
      profileId: preparation.profileId,
      transactionFileName: preparation.transactionFileName,
      extractionDirectoryPath: extractionPath,
      receiptFileCount: manifest.$1,
      receiptTotalBytes: manifest.$2,
      receiptManifestSha256: manifest.$3,
      sourceArchiveSha256: archiveFacts.$2,
      sourceArchiveLength: archiveFacts.$1,
      extractionDigest: await _digest(canonicalEvidence),
      verified: true,
    );
  }

  Future<(int, int)> _extractArchive({
    required File archive,
    required Directory destination,
    required int expectedEntries,
    required int expectedTotalBytes,
  }) async {
    final input = await archive.open(mode: FileMode.read);
    final seen = <String>{};
    var count = 0;
    var total = 0;
    try {
      if (utf8.decode(await _readExact(input, 8), allowMalformed: false) !=
          _magic) {
        throw const FormatException(
            'Receipt archive magic or version is invalid.');
      }
      final countBytes = await _readExact(input, 4);
      final declared = ByteData.sublistView(Uint8List.fromList(countBytes))
          .getUint32(0, Endian.big);
      if (declared != expectedEntries || declared > _maximumEntries) {
        throw const FormatException(
            'Receipt archive entry count differs from preparation.');
      }

      for (var index = 0; index < declared; index++) {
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
            total + fileLength > _maximumTotalBytes) {
          throw const FormatException(
              'Receipt archive entry exceeds safety limits.');
        }

        final relative = utf8.decode(
          await _readExact(input, pathLength),
          allowMalformed: false,
        );
        _validateRelativePath(relative);
        if (!seen.add(relative)) {
          throw const FormatException(
              'Receipt archive contains a duplicate path.');
        }
        final target = _safeTarget(destination, relative);
        await _createParents(destination, target.parent);
        if (await FileSystemEntity.type(target.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
          throw const FormatException(
              'Receipt extraction target already exists.');
        }

        final output = await openExclusiveFileForWrite(target);
        final sink = _sha256.newHashSink();
        var remaining = fileLength;
        try {
          while (remaining > 0) {
            final amount = remaining > 64 * 1024 ? 64 * 1024 : remaining;
            final chunk = await input.read(amount);
            if (chunk.length != amount) {
              throw const FormatException(
                  'Receipt archive payload is truncated.');
            }
            await output.writeFrom(chunk);
            sink.add(chunk);
            remaining -= chunk.length;
          }
          await output.flush();
        } finally {
          await output.close();
        }
        sink.close();
        await sink.hash();
        if (await target.length() != fileLength ||
            await FileSystemEntity.type(target.path, followLinks: false) !=
                FileSystemEntityType.file) {
          throw StateError(
              'Extracted receipt file failed its post-write check.');
        }
        total += fileLength;
        count++;
      }

      if (count != expectedEntries ||
          total != expectedTotalBytes ||
          await input.position() != await input.length()) {
        throw const FormatException(
            'Receipt archive inventory or trailing data is invalid.');
      }
      return (count, total);
    } finally {
      await input.close();
    }
  }

  File _safeTarget(Directory root, String relative) {
    final target = File(p.joinAll([root.path, ...relative.split('/')]));
    final normalizedRoot = p.normalize(p.absolute(root.path));
    final normalizedTarget = p.normalize(p.absolute(target.path));
    if (!p.isWithin(normalizedRoot, normalizedTarget)) {
      throw const FormatException(
          'Receipt target escaped private extraction directory.');
    }
    return target;
  }

  Future<void> _createParents(Directory root, Directory parent) async {
    final normalizedRoot = p.normalize(p.absolute(root.path));
    final normalizedParent = p.normalize(p.absolute(parent.path));
    if (normalizedParent != normalizedRoot &&
        !p.isWithin(normalizedRoot, normalizedParent)) {
      throw const FormatException(
          'Receipt parent escaped private extraction directory.');
    }
    if (normalizedParent == normalizedRoot) return;

    final relative = p.relative(normalizedParent, from: normalizedRoot);
    var current = root;
    for (final part in relative.split(p.separator)) {
      if (part.isEmpty || part == '.' || part == '..') {
        throw const FormatException(
            'Receipt directory path contains an unsafe segment.');
      }
      current = Directory(p.join(current.path, part));
      final type =
          await FileSystemEntity.type(current.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        await current.create(recursive: false);
      } else if (type != FileSystemEntityType.directory) {
        throw const FormatException(
            'Receipt extraction path contains a symlink or non-directory.');
      }
    }
  }

  void _validateRelativePath(String path) {
    if (path.isEmpty ||
        path.startsWith('/') ||
        path.startsWith('\\\\') ||
        path.contains('\u0000') ||
        path.contains('\\\\') ||
        RegExp(r'^[A-Za-z]:').hasMatch(path)) {
      throw const FormatException(
          'Receipt archive path is absolute or unsafe.');
    }
    final parts = path.split('/');
    if (parts.any((part) =>
        part.isEmpty || part == '.' || part == '..' || part.contains(':'))) {
      throw const FormatException(
          'Receipt archive path contains an unsafe segment.');
    }
  }

  Future<List<int>> _readExact(RandomAccessFile input, int count) async {
    final bytes = await input.read(count);
    if (bytes.length != count) {
      throw const FormatException('Receipt archive is truncated.');
    }
    return bytes;
  }

  Future<(int, int, String)> _manifest(Directory root) async {
    final files = <File>[];
    final pending = <Directory>[root];
    var total = 0;
    while (pending.isNotEmpty) {
      final directory = pending.removeLast();
      await for (final entity in directory.list(followLinks: false)) {
        final type =
            await FileSystemEntity.type(entity.path, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          pending.add(Directory(entity.path));
        } else if (type == FileSystemEntityType.file) {
          files.add(File(entity.path));
        } else {
          throw StateError(
              'Extracted receipt tree contains a symlink or special entry.');
        }
      }
    }
    files.sort((a, b) => p
        .relative(a.path, from: root.path)
        .compareTo(p.relative(b.path, from: root.path)));
    if (files.length > _maximumEntries) {
      throw StateError('Extracted receipt tree exceeds entry limit.');
    }
    final sink = _sha256.newHashSink();
    for (final file in files) {
      final relative = p.relative(file.path, from: root.path);
      final length = await file.length();
      total += length;
      if (total > _maximumTotalBytes) {
        throw StateError('Extracted receipt tree exceeds total byte limit.');
      }
      final facts = await _fileFacts(file);
      sink.add(utf8.encode('$relative\u0000$length\u0000${facts.$2}\n'));
    }
    sink.close();
    final digest = await sink.hash();
    return (
      files.length,
      total,
      digest.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(),
    );
  }

  Future<(int, String)> _fileFacts(File file) async {
    final length = await file.length();
    final sink = _sha256.newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    final hash = await sink.hash();
    return (
      length,
      hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(),
    );
  }

  Future<String> _digest(String value) async {
    final hash = await _sha256.hash(value.codeUnits);
    return hash.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

  bool _overlaps(String first, String second) {
    final a = p.normalize(p.absolute(first));
    final b = p.normalize(p.absolute(second));
    return a == b || p.isWithin(a, b) || p.isWithin(b, a);
  }
}
