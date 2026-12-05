import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_canonical_profile_path_resolver.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_generation_staging_adapter.dart';
import 'restore_rollback_receipt_inventory.dart';

enum SelectedGenerationIntegrityStatus {
  verified,
  mismatch,
  unavailable,
}

/// Read-only evidence from the final pre-install integrity comparison.
class SelectedGenerationFinalIntegrityReport {
  const SelectedGenerationFinalIntegrityReport({
    required this.profileId,
    required this.transactionPlanSha256,
    required this.canonicalDatabasePath,
    required this.canonicalDatabaseDirectoryPath,
    required this.canonicalReceiptDirectoryPath,
    required this.selectedSourceDatabasePath,
    required this.selectedSourceReceiptDirectoryPath,
    required this.stagedDatabasePath,
    required this.stagedDatabaseLength,
    required this.stagedDatabaseSha256,
    required this.stagedReceiptArchivePath,
    required this.stagedReceiptArchiveLength,
    required this.stagedReceiptArchiveSha256,
    required this.nativeStagingDirectoryPath,
    required this.canonicalPathsResolved,
    required this.selectedSourceDatabaseVerified,
    required this.selectedSourceReceiptsVerified,
    required this.stagedDatabaseVerified,
    required this.stagedReceiptArchiveVerified,
    required this.stagedArtifactsIsolated,
    required this.status,
    required this.evidenceDigest,
  });

  final String profileId;
  final String transactionPlanSha256;
  final String canonicalDatabasePath;
  final String canonicalDatabaseDirectoryPath;
  final String canonicalReceiptDirectoryPath;
  final String selectedSourceDatabasePath;
  final String selectedSourceReceiptDirectoryPath;
  final String stagedDatabasePath;
  final int stagedDatabaseLength;
  final String stagedDatabaseSha256;
  final String stagedReceiptArchivePath;
  final int stagedReceiptArchiveLength;
  final String stagedReceiptArchiveSha256;
  final String nativeStagingDirectoryPath;
  final bool canonicalPathsResolved;
  final bool selectedSourceDatabaseVerified;
  final bool selectedSourceReceiptsVerified;
  final bool stagedDatabaseVerified;
  final bool stagedReceiptArchiveVerified;
  final bool stagedArtifactsIsolated;
  final SelectedGenerationIntegrityStatus status;
  final String evidenceDigest;

  /// This report is read-only evidence. It never authorizes installation.
  bool get canInstall => false;
  bool get canReplaceCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Rechecks selected source, canonical profile locations, and staged copies
/// immediately before any future installation protocol.
///
/// The receipt archive digest/length must be supplied from the independently
/// authenticated archive verification result. This verifier does not treat a
/// directory manifest hash as an archive hash.
class RestoreCompensationSelectedGenerationFinalIntegrityVerifier {
  RestoreCompensationSelectedGenerationFinalIntegrityVerifier({
    required RestoreCompensationCanonicalProfilePathResolver pathResolver,
    RestoreRollbackReceiptInventoryBuilder? receiptInventoryBuilder,
  })  : _pathResolver = pathResolver,
        _receiptInventoryBuilder =
            receiptInventoryBuilder ?? RestoreRollbackReceiptInventoryBuilder();

  final RestoreCompensationCanonicalProfilePathResolver _pathResolver;
  final RestoreRollbackReceiptInventoryBuilder _receiptInventoryBuilder;
  final Sha256 _sha256 = Sha256();

  Future<SelectedGenerationFinalIntegrityReport> verify({
    required SelectedGenerationInstallationTransactionPlan plan,
    required File selectedSourceDatabase,
    required Directory selectedSourceReceipts,
    required SelectedGenerationStagedArtifact stagedDatabase,
    required SelectedGenerationStagedArtifact stagedReceiptArchive,
    required String authenticatedReceiptArchiveSha256,
    required int authenticatedReceiptArchiveLength,
    required String nativeStagingDirectoryPath,
  }) async {
    if (!RegExp(r'^[0-9a-f]{64}$')
            .hasMatch(authenticatedReceiptArchiveSha256) ||
        authenticatedReceiptArchiveLength < 0 ||
        stagedDatabase.kind != 'selected_database' ||
        stagedReceiptArchive.kind != 'selected_receipt_archive') {
      throw ArgumentError(
          'Final integrity evidence has invalid artifact identities.');
    }

    final canonical = await _pathResolver.resolve(plan.profileId);
    final canonicalPathsResolved = canonical.profileId == plan.profileId &&
        canonical.databasePath ==
            p.normalize(p.absolute(canonical.databasePath)) &&
        canonical.receiptDirectoryPath ==
            p.normalize(p.absolute(canonical.receiptDirectoryPath));

    final sourceDbFacts = await _fileFacts(selectedSourceDatabase);
    final sourceDatabaseVerified =
        sourceDbFacts.$1 == plan.sourceFingerprint.databaseLength &&
            sourceDbFacts.$2 == plan.sourceFingerprint.databaseSha256;

    final sourceReceipts = await _receiptInventoryBuilder.build(
      selectedSourceReceipts,
    );
    final sourceReceiptsVerified = sourceReceipts.fileCount ==
            plan.sourceFingerprint.receiptFileCount &&
        sourceReceipts.totalBytes == plan.sourceFingerprint.receiptTotalBytes &&
        await _receiptManifestDigest(sourceReceipts) ==
            plan.sourceFingerprint.receiptManifestSha256;

    final stagedDbFile = File(stagedDatabase.path);
    final stagedDbFacts = await _fileFacts(stagedDbFile);
    final stagedDatabaseVerified =
        stagedDbFacts.$1 == plan.sourceFingerprint.databaseLength &&
            stagedDbFacts.$2 == plan.sourceFingerprint.databaseSha256 &&
            stagedDatabase.length == stagedDbFacts.$1 &&
            stagedDatabase.sha256 == stagedDbFacts.$2;

    final stagedReceiptFile = File(stagedReceiptArchive.path);
    final stagedReceiptFacts = await _fileFacts(stagedReceiptFile);
    final stagedReceiptArchiveVerified =
        stagedReceiptFacts.$1 == authenticatedReceiptArchiveLength &&
            stagedReceiptFacts.$2 == authenticatedReceiptArchiveSha256 &&
            stagedReceiptArchive.length == stagedReceiptFacts.$1 &&
            stagedReceiptArchive.sha256 == stagedReceiptFacts.$2;

    final stagingRoot = p.normalize(p.absolute(nativeStagingDirectoryPath));
    final stagingRootIsDirectory =
        await FileSystemEntity.type(stagingRoot, followLinks: false) ==
            FileSystemEntityType.directory;
    final dbStagePath = p.normalize(p.absolute(stagedDatabase.path));
    final receiptStagePath = p.normalize(p.absolute(stagedReceiptArchive.path));
    final stagingRootOutsideCanonicalDirectories =
        !_isSameOrDescendant(stagingRoot, canonical.databaseDirectoryPath) &&
            !_isSameOrDescendant(stagingRoot, canonical.receiptDirectoryPath);
    final stagedArtifactsIsolated = stagingRootIsDirectory &&
        stagingRootOutsideCanonicalDirectories &&
        p.dirname(dbStagePath) == stagingRoot &&
        p.dirname(receiptStagePath) == stagingRoot &&
        dbStagePath != receiptStagePath &&
        dbStagePath != canonical.databasePath &&
        receiptStagePath != canonical.databasePath &&
        dbStagePath != canonical.receiptDirectoryPath &&
        receiptStagePath != canonical.receiptDirectoryPath;

    final allVerified = canonicalPathsResolved &&
        sourceDatabaseVerified &&
        sourceReceiptsVerified &&
        stagedDatabaseVerified &&
        stagedReceiptArchiveVerified &&
        stagedArtifactsIsolated;
    final canonicalEvidenceFields = [
      'MyMoneyManager.SelectedGenerationFinalIntegrityEvidence.v2',
      plan.profileId.value,
      plan.transactionPlanSha256,
      canonical.databasePath,
      canonical.databaseDirectoryPath,
      canonical.receiptDirectoryPath,
      sourceDbFacts.$1.toString(),
      sourceDbFacts.$2,
      sourceReceipts.fileCount.toString(),
      sourceReceipts.totalBytes.toString(),
      plan.sourceFingerprint.receiptManifestSha256,
      stagedDbFacts.$1.toString(),
      stagedDbFacts.$2,
      stagedReceiptFacts.$1.toString(),
      stagedReceiptFacts.$2,
      authenticatedReceiptArchiveLength.toString(),
      authenticatedReceiptArchiveSha256,
      canonicalPathsResolved.toString(),
      sourceDatabaseVerified.toString(),
      sourceReceiptsVerified.toString(),
      stagedDatabaseVerified.toString(),
      stagedReceiptArchiveVerified.toString(),
      stagingRootIsDirectory.toString(),
      stagingRootOutsideCanonicalDirectories.toString(),
      stagedArtifactsIsolated.toString(),
      p.normalize(p.absolute(selectedSourceDatabase.path)),
      p.normalize(p.absolute(selectedSourceReceipts.path)),
      dbStagePath,
      stagedDbFacts.$1.toString(),
      stagedDbFacts.$2,
      receiptStagePath,
      stagedReceiptFacts.$1.toString(),
      stagedReceiptFacts.$2,
      stagingRoot,
    ];

    // Length-prefix each UTF-8 field. Delimiter-joining paths is ambiguous
    // when a valid path contains the delimiter character.
    final canonicalEvidence = BytesBuilder(copy: false);
    final fieldCountBytes =
        utf8.encode(canonicalEvidenceFields.length.toString());
    canonicalEvidence.add(utf8.encode('${fieldCountBytes.length}:'));
    canonicalEvidence.add(fieldCountBytes);
    for (final field in canonicalEvidenceFields) {
      final encodedField = utf8.encode(field);
      canonicalEvidence.add(utf8.encode('${encodedField.length}:'));
      canonicalEvidence.add(encodedField);
    }

    final evidenceDigest = (await _sha256.hash(canonicalEvidence.takeBytes()))
        .bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();

    return SelectedGenerationFinalIntegrityReport(
      profileId: plan.profileId.value,
      transactionPlanSha256: plan.transactionPlanSha256,
      canonicalDatabasePath: canonical.databasePath,
      canonicalDatabaseDirectoryPath: canonical.databaseDirectoryPath,
      canonicalReceiptDirectoryPath: canonical.receiptDirectoryPath,
      selectedSourceDatabasePath:
          p.normalize(p.absolute(selectedSourceDatabase.path)),
      selectedSourceReceiptDirectoryPath:
          p.normalize(p.absolute(selectedSourceReceipts.path)),
      stagedDatabasePath: dbStagePath,
      stagedDatabaseLength: stagedDbFacts.$1,
      stagedDatabaseSha256: stagedDbFacts.$2,
      stagedReceiptArchivePath: receiptStagePath,
      stagedReceiptArchiveLength: stagedReceiptFacts.$1,
      stagedReceiptArchiveSha256: stagedReceiptFacts.$2,
      nativeStagingDirectoryPath: stagingRoot,
      canonicalPathsResolved: canonicalPathsResolved,
      selectedSourceDatabaseVerified: sourceDatabaseVerified,
      selectedSourceReceiptsVerified: sourceReceiptsVerified,
      stagedDatabaseVerified: stagedDatabaseVerified,
      stagedReceiptArchiveVerified: stagedReceiptArchiveVerified,
      stagedArtifactsIsolated: stagedArtifactsIsolated,
      status: allVerified
          ? SelectedGenerationIntegrityStatus.verified
          : SelectedGenerationIntegrityStatus.mismatch,
      evidenceDigest: evidenceDigest,
    );
  }

  bool _isSameOrDescendant(String path, String directory) {
    final normalizedPath = p.normalize(p.absolute(path));
    final normalizedDirectory = p.normalize(p.absolute(directory));
    return normalizedPath == normalizedDirectory ||
        p.isWithin(normalizedDirectory, normalizedPath);
  }

  Future<(int, String)> _fileFacts(File file) async {
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException(
          'Integrity input is missing or is not a regular file.', file.path);
    }

    // Read metadata and bytes through one open handle so a path replacement
    // between separate length/openRead operations cannot pair facts from
    // different file objects.
    final handle = await file.open(mode: FileMode.read);
    final sink = _sha256.newHashSink();
    late final int length;
    var bytesRead = 0;
    try {
      length = await handle.length();
      while (true) {
        final chunk = await handle.read(64 * 1024);
        if (chunk.isEmpty) break;
        bytesRead += chunk.length;
        if (bytesRead > length) {
          throw FileSystemException(
            'Integrity input changed size while being hashed.',
            file.path,
          );
        }
        sink.add(chunk);
      }
      final lengthAfterRead = await handle.length();
      if (bytesRead != length || lengthAfterRead != length) {
        throw FileSystemException(
          'Integrity input changed size while being hashed.',
          file.path,
        );
      }
    } finally {
      await handle.close();
    }

    sink.close();
    final digest = await sink.hash();
    final hex =
        digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return (length, hex);
  }

  Future<String> _receiptManifestDigest(
    RestoreReceiptInventory inventory,
  ) async {
    // Keep byte-for-byte parity with the fingerprint builder:
    // UTF-8(relativePath + NUL + length + NUL + lowercase SHA-256 + LF).
    final sink = _sha256.newHashSink();
    for (final record in inventory.records) {
      sink.add(utf8.encode(
        '${record.relativePath}\u0000${record.length}\u0000${record.sha256}\n',
      ));
    }
    sink.close();
    final digest = await sink.hash();
    return digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
