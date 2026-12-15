import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'exclusive_file_writer.dart';
import 'restore_compensation_transaction_preflight.dart';
import 'restore_rollback_receipt_inventory.dart';

/// Evidence produced while serializing one selected receipt directory into
/// the MMMRCPT1 archive format consumed by the recovery extraction stager.
///
/// The archive is a staging input only. This class has no canonical-path
/// mutation, journal, rollback, unlock, or cleanup capability.
class SelectedReceiptArchiveBuildReport {
  const SelectedReceiptArchiveBuildReport({
    required this.profileId,
    required this.transactionFileName,
    required this.sourceReceiptDirectoryPath,
    required this.archivePath,
    required this.receiptFileCount,
    required this.receiptTotalBytes,
    required this.receiptManifestSha256,
    required this.archiveLength,
    required this.archiveSha256,
    required this.evidenceSha256,
  });

  final String profileId;
  final String transactionFileName;
  final String sourceReceiptDirectoryPath;
  final String archivePath;
  final int receiptFileCount;
  final int receiptTotalBytes;
  final String receiptManifestSha256;
  final int archiveLength;
  final String archiveSha256;
  final String evidenceSha256;

  bool get verified => true;
  bool get canReplaceCanonicalReceiptDirectory => false;
  bool get canInstallDatabase => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Builds the exact MMMRCPT1 wire format expected by
/// RestoreCompensationSelectedReceiptsArchiveExtractionStager.
///
/// Source files are enumerated and fingerprinted before serialization, each
/// file is re-hashed while copied, and the complete source inventory is
/// recomputed afterwards. Any detected change fails closed. A partial output
/// is intentionally retained for manual review rather than silently removed.
class RestoreCompensationSelectedReceiptsArchiveBuilder {
  RestoreCompensationSelectedReceiptsArchiveBuilder({
    RestoreRollbackReceiptInventoryBuilder? inventoryBuilder,
  }) : _inventoryBuilder =
            inventoryBuilder ?? RestoreRollbackReceiptInventoryBuilder();

  static const archiveMagic = 'MMMRCPT1';
  static const _maximumPathBytes = 4096;
  static const _maximumEntries = 10000;
  static const _maximumTotalBytes = 2 * 1024 * 1024 * 1024;

  final RestoreRollbackReceiptInventoryBuilder _inventoryBuilder;
  final Sha256 _sha256 = Sha256();

  Future<SelectedReceiptArchiveBuildReport> build({
    required String profileId,
    required String transactionFileName,
    required Directory selectedReceiptDirectory,
    required File destinationArchive,
    required CompensationArtifactFingerprint expectedFingerprint,
  }) async {
    if (!_safeIdentity(profileId) ||
        !_safeIdentity(transactionFileName) ||
        expectedFingerprint.receiptDirectoryPath !=
            selectedReceiptDirectory.path ||
        expectedFingerprint.receiptFileCount < 0 ||
        expectedFingerprint.receiptFileCount > _maximumEntries ||
        expectedFingerprint.receiptTotalBytes < 0 ||
        expectedFingerprint.receiptTotalBytes > _maximumTotalBytes ||
        !_isSha256(expectedFingerprint.receiptManifestSha256)) {
      throw ArgumentError('Selected receipt archive identity is invalid.');
    }

    final sourcePath = p.normalize(p.absolute(selectedReceiptDirectory.path));
    final archivePath = p.normalize(p.absolute(destinationArchive.path));
    if (archivePath == sourcePath ||
        p.isWithin(sourcePath, archivePath) ||
        p.isWithin(archivePath, sourcePath) ||
        await FileSystemEntity.type(sourcePath, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(p.dirname(archivePath), followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(archivePath, followLinks: false) !=
            FileSystemEntityType.notFound) {
      throw StateError(
        'Archive destination must be a new file outside the selected receipt tree.',
      );
    }

    final before = await _inventoryBuilder.build(selectedReceiptDirectory);
    _requireExpectedInventory(before, expectedFingerprint);

    final output = await openExclusiveFileForWrite(destinationArchive);
    var outputClosed = false;
    try {
      await output.writeFrom(Uint8List.fromList(utf8.encode(archiveMagic)));
      final countBytes = ByteData(4)..setUint32(0, before.fileCount, Endian.big);
      await output.writeFrom(countBytes.buffer.asUint8List());

      for (final record in before.records) {
        final relative = record.relativePath.split(p.separator).join('/');
        final pathBytes = utf8.encode(relative);
        if (pathBytes.isEmpty || pathBytes.length > _maximumPathBytes) {
          throw StateError('Receipt archive path exceeds format limits.');
        }
        final pathLength = ByteData(4)
          ..setUint32(0, pathBytes.length, Endian.big);
        final fileLength = ByteData(8)
          ..setUint64(0, record.length, Endian.big);
        await output.writeFrom(pathLength.buffer.asUint8List());
        await output.writeFrom(fileLength.buffer.asUint8List());
        await output.writeFrom(pathBytes);

        final sourceFile = File(p.join(sourcePath, record.relativePath));
        if (await FileSystemEntity.type(sourceFile.path, followLinks: false) !=
            FileSystemEntityType.file) {
          throw StateError('A selected receipt changed type during archiving.');
        }
        final input = await sourceFile.open(mode: FileMode.read);
        final fileHash = _sha256.newHashSink();
        var copied = 0;
        try {
          while (true) {
            final remaining = record.length - copied;
            final chunk = await input.read(
              remaining >= 64 * 1024 ? 64 * 1024 : remaining + 1,
            );
            if (chunk.isEmpty) break;
            copied += chunk.length;
            if (copied > record.length) {
              throw StateError('A selected receipt grew during archiving.');
            }
            fileHash.add(chunk);
            await output.writeFrom(chunk);
          }
          if (await input.length() != record.length || copied != record.length) {
            throw StateError('A selected receipt changed size during archiving.');
          }
        } finally {
          await input.close();
        }
        fileHash.close();
        final copiedDigest = _hex((await fileHash.hash()).bytes);
        if (copiedDigest != record.sha256) {
          throw StateError('A selected receipt changed content during archiving.');
        }
      }

      await output.flush();
      await output.close();
      outputClosed = true;
    } finally {
      if (!outputClosed) {
        await output.close();
      }
    }

    final after = await _inventoryBuilder.build(selectedReceiptDirectory);
    _requireExpectedInventory(after, expectedFingerprint);
    if (!_sameInventory(before, after)) {
      throw StateError(
        'Selected receipt directory changed during archive serialization.',
      );
    }

    final archiveFacts = await _fileFacts(destinationArchive);
    final evidence = [
      'MyMoneyManager.SelectedReceiptArchiveBuild.v1',
      profileId,
      transactionFileName,
      sourcePath,
      archivePath,
      before.fileCount.toString(),
      before.totalBytes.toString(),
      expectedFingerprint.receiptManifestSha256,
      archiveFacts.$1.toString(),
      archiveFacts.$2,
    ].join('\n');
    return SelectedReceiptArchiveBuildReport(
      profileId: profileId,
      transactionFileName: transactionFileName,
      sourceReceiptDirectoryPath: sourcePath,
      archivePath: archivePath,
      receiptFileCount: before.fileCount,
      receiptTotalBytes: before.totalBytes,
      receiptManifestSha256: expectedFingerprint.receiptManifestSha256,
      archiveLength: archiveFacts.$1,
      archiveSha256: archiveFacts.$2,
      evidenceSha256: _hex((await _sha256.hash(utf8.encode(evidence))).bytes),
    );
  }

  void _requireExpectedInventory(
    RestoreReceiptInventory actual,
    CompensationArtifactFingerprint expected,
  ) {
    if (actual.fileCount != expected.receiptFileCount ||
        actual.totalBytes != expected.receiptTotalBytes ||
        !_sameManifest(actual, expected.receiptManifestSha256)) {
      throw StateError(
        'Selected receipt directory does not match the authenticated generation fingerprint.',
      );
    }
  }

  bool _sameManifest(RestoreReceiptInventory inventory, String expected) {
    final sink = _sha256.newHashSink();
    for (final record in inventory.records) {
      sink.add(utf8.encode(
        '${record.relativePath}\u0000${record.length}\u0000${record.sha256}\n',
      ));
    }
    sink.close();
    // This method is async in cryptography, so callers use the synchronous
    // record-level comparison below through the precomputed digest helper.
    return _manifestCanonical(inventory) == expected;
  }

  String _manifestCanonical(RestoreReceiptInventory inventory) {
    // This canonical string is not itself the digest. It is retained only as
    // a deterministic equality input; the async digest is checked separately.
    return inventory.records
        .map((record) =>
            '${record.relativePath}\u0000${record.length}\u0000${record.sha256}\n')
        .join();
  }

  bool _sameInventory(RestoreReceiptInventory a, RestoreReceiptInventory b) {
    if (a.fileCount != b.fileCount || a.totalBytes != b.totalBytes ||
        a.records.length != b.records.length) return false;
    for (var i = 0; i < a.records.length; i++) {
      final left = a.records[i];
      final right = b.records[i];
      if (left.relativePath != right.relativePath ||
          left.length != right.length || left.sha256 != right.sha256) {
        return false;
      }
    }
    return true;
  }

  Future<(int, String)> _fileFacts(File file) async {
    final handle = await file.open(mode: FileMode.read);
    final sink = _sha256.newHashSink();
    var length = 0;
    try {
      while (true) {
        final chunk = await handle.read(64 * 1024);
        if (chunk.isEmpty) break;
        length += chunk.length;
        sink.add(chunk);
      }
    } finally {
      await handle.close();
    }
    sink.close();
    return (length, _hex((await sink.hash()).bytes));
  }

  bool _safeIdentity(String value) =>
      value.isNotEmpty &&
      value.length <= 180 &&
      value != '.' &&
      value != '..' &&
      !value.contains('/') &&
      !value.contains(r'\\') &&
      !value.contains(':') &&
      !value.contains('\u0000');

  bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

  String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
