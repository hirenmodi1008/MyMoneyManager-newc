import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_receipts_archive_extraction_stager.dart';
import 'restore_compensation_selected_receipts_installation_transaction_preparation.dart';

class SelectedReceiptsNativeDurabilityReport {
  const SelectedReceiptsNativeDurabilityReport({
    required this.profileId,
    required this.transactionFileName,
    required this.extractionDirectoryPath,
    required this.receiptFileCount,
    required this.receiptDirectoryCount,
    required this.receiptTotalBytes,
    required this.receiptManifestSha256,
    required this.nativeFilesSynced,
    required this.nativeDirectoriesSynced,
    required this.stagingParentSynced,
    required this.sourceArchiveSha256,
    required this.preparationDigest,
    required this.durabilityEvidenceDigest,
  });

  final String profileId;
  final String transactionFileName;
  final String extractionDirectoryPath;
  final int receiptFileCount;
  final int receiptDirectoryCount;
  final int receiptTotalBytes;
  final String receiptManifestSha256;
  final bool nativeFilesSynced;
  final bool nativeDirectoriesSynced;
  final bool stagingParentSynced;
  final String sourceArchiveSha256;
  final String preparationDigest;
  final String durabilityEvidenceDigest;

  bool get fullyDurable =>
      nativeFilesSynced &&
      nativeDirectoriesSynced &&
      stagingParentSynced &&
      SelectedReceiptsNativeDurabilityReport._isSha256(receiptManifestSha256) &&
      SelectedReceiptsNativeDurabilityReport._isSha256(
          durabilityEvidenceDigest);

  bool get canInstallCanonicalReceipts => false;
  bool get canReplaceCanonicalReceiptDirectory => false;
  bool get canInstallDatabase => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;

  static bool _isSha256(String value) =>
      RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
}

/// Revalidates the extracted tree, requests native file/directory fsync on
/// Android/iOS, and rechecks the manifest after the native operation.
/// This produces durability evidence only; it does not install receipts.
class RestoreCompensationSelectedReceiptsNativeDurabilityVerifier {
  final Sha256 _sha256 = Sha256();

  Future<SelectedReceiptsNativeDurabilityReport> verify({
    required SelectedReceiptsInstallationTransactionPreparation preparation,
    required SelectedReceiptsArchiveExtractionReport extraction,
    required RestoreCompensationNativeCapabilityProbe nativeProbe,
  }) async {
    if (!extraction.verified ||
        !extraction.isPrivateStagingOnly ||
        extraction.canInstallCanonicalReceipts ||
        extraction.canReplaceCanonicalReceiptDirectory ||
        extraction.canInstallDatabase ||
        extraction.canAppendJournal ||
        extraction.canRollback ||
        extraction.canUnlockProfile ||
        extraction.canDeleteArtifacts ||
        extraction.profileId != preparation.profileId ||
        extraction.transactionFileName != preparation.transactionFileName ||
        extraction.sourceArchiveSha256 != preparation.stagedArchiveSha256 ||
        extraction.sourceArchiveLength != preparation.stagedArchiveLength ||
        !_isSha256(extraction.receiptManifestSha256) ||
        !_isSha256(extraction.extractionDigest)) {
      throw StateError(
          'Extracted receipt evidence does not match transaction preparation.');
    }

    final extractionCanonical = [
      extraction.profileId,
      extraction.transactionFileName,
      p.normalize(p.absolute(extraction.extractionDirectoryPath)),
      extraction.receiptFileCount.toString(),
      extraction.receiptTotalBytes.toString(),
      extraction.receiptManifestSha256,
      extraction.sourceArchiveSha256,
      extraction.sourceArchiveLength.toString(),
      preparation.preparationDigest,
    ].join('\n');
    if (await _digest(extractionCanonical) != extraction.extractionDigest) {
      throw StateError('Receipt extraction evidence digest is invalid.');
    }

    final root = p.normalize(p.absolute(preparation.stagingDirectoryPath));
    final extractionPath =
        p.normalize(p.absolute(extraction.extractionDirectoryPath));
    final canonical =
        p.normalize(p.absolute(preparation.canonicalReceiptDirectoryPath));
    if (p.dirname(extractionPath) != root ||
        _overlaps(extractionPath, canonical) ||
        _overlaps(root, canonical) ||
        await FileSystemEntity.type(root, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(extractionPath, followLinks: false) !=
            FileSystemEntityType.directory) {
      throw StateError(
          'Extracted receipt tree is outside isolated private staging.');
    }

    final before = await _manifest(Directory(extractionPath));
    if (before.$1 != extraction.receiptFileCount ||
        before.$2 != extraction.receiptTotalBytes ||
        before.$3 != extraction.receiptManifestSha256) {
      throw StateError(
          'Extracted receipt tree changed before native durability sync.');
    }

    final capabilities = await nativeProbe.inspect();
    if (!capabilities.nativeBridgeAvailable ||
        !capabilities.durableFileSync ||
        !capabilities.durableDirectorySync) {
      throw StateError(
          'Native durable file and directory sync capabilities are unavailable.');
    }
    final directoryName = p.basename(extractionPath);
    final native = await nativeProbe.syncExtractedReceiptTree(directoryName);
    if (native == null ||
        native.fileCount != before.$1 ||
        native.directoryCount < 1 ||
        native.totalBytes != before.$2) {
      throw StateError(
          'Native receipt file or directory fsync was unavailable or incomplete.');
    }

    final after = await _manifest(Directory(extractionPath));
    if (after != before ||
        await FileSystemEntity.type(extractionPath, followLinks: false) !=
            FileSystemEntityType.directory) {
      throw StateError(
          'Extracted receipt tree changed during native durability verification.');
    }

    final evidenceCanonical = [
      preparation.profileId,
      preparation.transactionFileName,
      extractionPath,
      after.$1.toString(),
      native.directoryCount.toString(),
      after.$2.toString(),
      after.$3,
      'native_files_synced=true',
      'native_directories_synced=true',
      'staging_parent_synced=true',
      preparation.stagedArchiveSha256,
      preparation.preparationDigest,
      extraction.extractionDigest,
    ].join('\n');

    return SelectedReceiptsNativeDurabilityReport(
      profileId: preparation.profileId,
      transactionFileName: preparation.transactionFileName,
      extractionDirectoryPath: extractionPath,
      receiptFileCount: after.$1,
      receiptDirectoryCount: native.directoryCount,
      receiptTotalBytes: after.$2,
      receiptManifestSha256: after.$3,
      nativeFilesSynced: true,
      nativeDirectoriesSynced: true,
      stagingParentSynced: true,
      sourceArchiveSha256: preparation.stagedArchiveSha256,
      preparationDigest: preparation.preparationDigest,
      durabilityEvidenceDigest: await _digest(evidenceCanonical),
    );
  }

  Future<(int, int, String)> _manifest(Directory root) async {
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
          files.add(File(entity.path));
        } else {
          throw StateError('Receipt tree contains a symlink or special entry.');
        }
      }
    }
    files.sort((a, b) => p
        .relative(a.path, from: root.path)
        .compareTo(p.relative(b.path, from: root.path)));
    if (files.length > 10000) {
      throw StateError('Receipt tree exceeds the file-count limit.');
    }
    final sink = _sha256.newHashSink();
    for (final file in files) {
      final relative = p.relative(file.path, from: root.path);
      final length = await file.length();
      total += length;
      if (total > 2 * 1024 * 1024 * 1024) {
        throw StateError('Receipt tree exceeds the byte limit.');
      }
      final fileHash = _sha256.newHashSink();
      await for (final chunk in file.openRead()) {
        fileHash.add(chunk);
      }
      fileHash.close();
      final digest = await fileHash.hash();
      final hex = digest.bytes
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      sink.add(utf8.encode('$relative\u0000$length\u0000$hex\n'));
    }
    sink.close();
    final manifest = await sink.hash();
    return (
      files.length,
      total,
      manifest.bytes
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join(),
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
