import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_evidence_binding.dart';
import 'restore_compensation_selected_generation_final_integrity_verifier.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_generation_journal_append_preparation.dart';
import 'restore_compensation_selected_generation_journal_commit_gate.dart';
import 'restore_compensation_selected_receipts_installation_authorization_gate.dart';
import 'restore_compensation_transaction_protocol.dart';

enum SelectedReceiptsInstallationPreflightStatus {
  verified,
  mismatch,
  unavailable,
}

/// Read-only preflight evidence for the selected receipt archive and staged
/// database. This report is not an installation capability.
class SelectedReceiptsInstallationPreflightReport {
  const SelectedReceiptsInstallationPreflightReport({
    required this.status,
    required this.profileId,
    required this.transactionFileName,
    required this.journalSnapshotCount,
    required this.journalIntentSha256,
    required this.stagedReceiptArchiveSha256,
    required this.stagedReceiptArchiveLength,
    required this.archiveEntryCount,
    required this.archiveTotalBytes,
    required this.stagedDatabaseSha256,
    required this.stagedDatabaseLength,
    required this.stagingDirectoryVerified,
    required this.receiptArchiveStructureVerified,
    required this.detailCode,
  });

  final SelectedReceiptsInstallationPreflightStatus status;
  final String profileId;
  final String transactionFileName;
  final int journalSnapshotCount;
  final String journalIntentSha256;
  final String stagedReceiptArchiveSha256;
  final int stagedReceiptArchiveLength;
  final int archiveEntryCount;
  final int archiveTotalBytes;
  final String stagedDatabaseSha256;
  final int stagedDatabaseLength;
  final bool stagingDirectoryVerified;
  final bool receiptArchiveStructureVerified;
  final String detailCode;

  bool get preflightVerified =>
      status == SelectedReceiptsInstallationPreflightStatus.verified;
  bool get canInstallReceipts => false;
  bool get canInstallDatabase => false;
  bool get canReplaceCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Performs read-only, last-moment staging and archive-format checks before
/// any future receipts installation implementation. It never extracts,
/// renames, appends, promotes, deletes, or changes canonical profile files.
class RestoreCompensationSelectedReceiptsInstallationPreflight {
  static const _magic = 'MMMRCPT1';
  static const _maximumEntries = 10000;
  static const _maximumTotalBytes = 2 * 1024 * 1024 * 1024;
  static const _maximumPathBytes = 4096;

  final Sha256 _sha256 = Sha256();

  Future<SelectedReceiptsInstallationPreflightReport> verify({
    required SelectedReceiptsInstallationExecutionAuthorization authorization,
    required SelectedGenerationJournalCommitAuthorization journalAuthorization,
    required SelectedGenerationJournalAppendPreparation preparation,
    required SelectedGenerationInstallationTransactionPlan plan,
    required SelectedGenerationInstallationEvidenceBinding binding,
    required SelectedGenerationFinalIntegrityReport integrity,
    required NativeDurableCompensationTransactionJournalStore journalStore,
  }) async {
    _validateBindings(
      authorization: authorization,
      journalAuthorization: journalAuthorization,
      preparation: preparation,
      plan: plan,
      binding: binding,
      integrity: integrity,
      journalStore: journalStore,
    );

    final canonical = [
      authorization.profileId,
      authorization.transactionFileName,
      'AUTHORIZE SELECTED RECEIPTS STEP ${authorization.profileId}',
      '6',
      authorization.journalIntentSha256,
      authorization.evidenceBindingSha256,
      authorization.finalIntegrityEvidenceSha256,
      authorization.stagedReceiptArchivePath,
      authorization.stagedReceiptArchiveLength.toString(),
      authorization.stagedReceiptArchiveSha256,
      authorization.stagedDatabasePath,
      authorization.stagedDatabaseLength.toString(),
      authorization.stagedDatabaseSha256,
    ].join('\n');
    if (await _digest(canonical) != authorization.authorizationDigest) {
      throw StateError('Receipts-step authorization digest is invalid.');
    }
    final journalAuthorizationCanonical = [
      journalAuthorization.profileId,
      journalAuthorization.transactionFileName,
      'COMMIT INSTALLATION JOURNAL ${journalAuthorization.profileId}',
      journalAuthorization.expectedSnapshotCount.toString(),
      journalAuthorization.expectedPreviousSnapshotSha256,
      journalAuthorization.proposedInFlightSnapshotSha256,
      journalAuthorization.evidenceBindingSha256,
    ].join('\n');
    if (await _digest(journalAuthorizationCanonical) !=
        journalAuthorization.authorizationDigest) {
      throw StateError(
          'Original journal append authorization digest is invalid.');
    }
    final bindingCanonical = [
      binding.profileId,
      binding.markerPath,
      binding.markerDigest,
      binding.transactionFileName,
      binding.explicitChoice.name,
      binding.preservationPlanSha256,
      binding.transactionPlanSha256,
      binding.finalIntegrityEvidenceDigest,
      binding.canonicalDatabasePath,
      binding.canonicalReceiptDirectoryPath,
      binding.selectedSourceDatabasePath,
      binding.selectedSourceReceiptDirectoryPath,
      binding.stagingDirectoryPath,
      binding.stagedDatabasePath,
      '${binding.stagedDatabaseLength}',
      binding.stagedDatabaseSha256,
      binding.stagedReceiptArchivePath,
      '${binding.stagedReceiptArchiveLength}',
      binding.stagedReceiptArchiveSha256,
      '${binding.journalSnapshotCount}',
      binding.journalPhase.name,
      binding.latestJournalDigest,
      binding.nextJournalIntentDigest,
    ].join('\n');
    if (await _digest(bindingCanonical) != binding.bindingDigest) {
      throw StateError('Installation evidence binding digest is invalid.');
    }

    final snapshots = await journalStore.readSnapshots();
    if (snapshots.length != 6) {
      throw StateError(
          'Journal is no longer at the verified six-snapshot receipts-intent boundary.');
    }
    final previous = snapshots[4].encode();
    final latest = snapshots[5].encode();
    final latestDigest = await _digest(latest);
    if (previous != preparation.expectedPreviousSnapshot ||
        latest != preparation.proposedInFlightSnapshot ||
        latestDigest != authorization.journalIntentSha256 ||
        latestDigest != binding.nextJournalIntentDigest ||
        snapshots[5].profileId.value != authorization.profileId ||
        snapshots[5].phase !=
            CompensationTransactionPhase.liveReceiptsPreserved ||
        snapshots[5].inFlightOperation !=
            CompensationTransactionOperation.installSelectedReceipts ||
        snapshots[5].completedOperations.length != 2) {
      throw StateError(
          'Native journal changed after receipts-step authorization.');
    }

    final stagingRoot =
        p.normalize(p.absolute(integrity.nativeStagingDirectoryPath));
    final archivePath =
        p.normalize(p.absolute(authorization.stagedReceiptArchivePath));
    final databasePath =
        p.normalize(p.absolute(authorization.stagedDatabasePath));
    if (p.dirname(archivePath) != stagingRoot ||
        p.dirname(databasePath) != stagingRoot ||
        _overlaps(stagingRoot, integrity.canonicalDatabasePath) ||
        _overlaps(stagingRoot, integrity.canonicalReceiptDirectoryPath) ||
        await FileSystemEntity.type(stagingRoot, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(archivePath, followLinks: false) !=
            FileSystemEntityType.file ||
        await FileSystemEntity.type(databasePath, followLinks: false) !=
            FileSystemEntityType.file) {
      throw StateError(
          'Native staging directory or staged artifact entry type is unsafe.');
    }

    final archiveFacts = await _fileFacts(File(archivePath));
    final databaseFacts = await _fileFacts(File(databasePath));
    if (archiveFacts.$1 != authorization.stagedReceiptArchiveLength ||
        archiveFacts.$2 != authorization.stagedReceiptArchiveSha256 ||
        databaseFacts.$1 != authorization.stagedDatabaseLength ||
        databaseFacts.$2 != authorization.stagedDatabaseSha256) {
      throw StateError(
          'Staged database or receipt archive changed after authorization.');
    }

    final archive = await _inspectReceiptArchive(
      File(archivePath),
      expectedEntries: plan.sourceFingerprint.receiptFileCount,
      expectedTotalBytes: plan.sourceFingerprint.receiptTotalBytes,
    );

    return SelectedReceiptsInstallationPreflightReport(
      status: SelectedReceiptsInstallationPreflightStatus.verified,
      profileId: authorization.profileId,
      transactionFileName: authorization.transactionFileName,
      journalSnapshotCount: snapshots.length,
      journalIntentSha256: latestDigest,
      stagedReceiptArchiveSha256: archiveFacts.$2,
      stagedReceiptArchiveLength: archiveFacts.$1,
      archiveEntryCount: archive.$1,
      archiveTotalBytes: archive.$2,
      stagedDatabaseSha256: databaseFacts.$2,
      stagedDatabaseLength: databaseFacts.$1,
      stagingDirectoryVerified: true,
      receiptArchiveStructureVerified: true,
      detailCode: 'RECEIPTS_PREFLIGHT_VERIFIED_READ_ONLY',
    );
  }

  void _validateBindings({
    required SelectedReceiptsInstallationExecutionAuthorization authorization,
    required SelectedGenerationJournalCommitAuthorization journalAuthorization,
    required SelectedGenerationJournalAppendPreparation preparation,
    required SelectedGenerationInstallationTransactionPlan plan,
    required SelectedGenerationInstallationEvidenceBinding binding,
    required SelectedGenerationFinalIntegrityReport integrity,
    required NativeDurableCompensationTransactionJournalStore journalStore,
  }) {
    if (!authorization.authorizesOnlyReceiptsStepPreparation ||
        authorization.canInstallReceipts ||
        authorization.canInstallDatabase ||
        authorization.canReplaceCanonicalFiles ||
        authorization.canRollback ||
        authorization.canUnlockProfile ||
        authorization.canDeleteArtifacts ||
        authorization.profileId != plan.profileId.value ||
        authorization.transactionFileName != plan.transactionFileName ||
        authorization.transactionFileName != journalStore.transactionFileName ||
        authorization.journalSnapshotCount != 6 ||
        authorization.journalIntentSha256 !=
            journalAuthorization.proposedInFlightSnapshotSha256 ||
        authorization.evidenceBindingSha256 != binding.bindingDigest ||
        authorization.finalIntegrityEvidenceSha256 !=
            integrity.evidenceDigest ||
        authorization.stagedReceiptArchivePath !=
            integrity.stagedReceiptArchivePath ||
        authorization.stagedReceiptArchiveLength !=
            integrity.stagedReceiptArchiveLength ||
        authorization.stagedReceiptArchiveSha256 !=
            integrity.stagedReceiptArchiveSha256 ||
        authorization.stagedDatabasePath != integrity.stagedDatabasePath ||
        authorization.stagedDatabaseLength != integrity.stagedDatabaseLength ||
        authorization.stagedDatabaseSha256 != integrity.stagedDatabaseSha256 ||
        preparation.profileId != plan.profileId.value ||
        preparation.transactionFileName != plan.transactionFileName ||
        preparation.evidenceBindingSha256 != binding.bindingDigest ||
        binding.profileId != plan.profileId.value ||
        binding.transactionFileName != plan.transactionFileName ||
        binding.markerPath != plan.markerPath ||
        binding.markerDigest != plan.markerDigest ||
        binding.explicitChoice != plan.choice ||
        binding.transactionPlanSha256 != plan.transactionPlanSha256 ||
        binding.journalSnapshotCount != 5 ||
        binding.journalPhase !=
            CompensationTransactionPhase.liveReceiptsPreserved ||
        integrity.status != SelectedGenerationIntegrityStatus.verified ||
        integrity.profileId != plan.profileId.value ||
        integrity.transactionPlanSha256 != plan.transactionPlanSha256 ||
        !integrity.stagedArtifactsIsolated ||
        !integrity.stagedDatabaseVerified ||
        !integrity.stagedReceiptArchiveVerified ||
        !integrity.canonicalPathsResolved ||
        !integrity.selectedSourceDatabaseVerified ||
        !integrity.selectedSourceReceiptsVerified ||
        !_isSha256(authorization.authorizationDigest) ||
        !_isSha256(authorization.journalIntentSha256) ||
        !_isSha256(authorization.evidenceBindingSha256) ||
        !_isSha256(authorization.finalIntegrityEvidenceSha256)) {
      throw StateError(
          'Receipts-step preflight evidence is not consistently profile-bound.');
    }
  }

  Future<(int, int)> _inspectReceiptArchive(
    File file, {
    required int expectedEntries,
    required int expectedTotalBytes,
  }) async {
    if (expectedEntries < 0 ||
        expectedEntries > _maximumEntries ||
        expectedTotalBytes < 0 ||
        expectedTotalBytes > _maximumTotalBytes) {
      throw const FormatException(
          'Authenticated receipt inventory exceeds archive limits.');
    }

    final input = await file.open(mode: FileMode.read);
    final seen = <String>{};
    var total = 0;
    var count = 0;
    try {
      final magic = await _readExact(input, 8);
      if (utf8.decode(magic, allowMalformed: false) != _magic) {
        throw const FormatException(
            'Receipt archive magic or version is invalid.');
      }
      final countBytes = await _readExact(input, 4);
      final declaredCount = ByteData.sublistView(Uint8List.fromList(countBytes))
          .getUint32(0, Endian.big);
      if (declaredCount != expectedEntries || declaredCount > _maximumEntries) {
        throw const FormatException(
            'Receipt archive entry count differs from authenticated inventory.');
      }

      for (var index = 0; index < declaredCount; index++) {
        final pathLengthBytes = await _readExact(input, 4);
        final pathLength =
            ByteData.sublistView(Uint8List.fromList(pathLengthBytes))
                .getUint32(0, Endian.big);
        final lengthBytes = await _readExact(input, 8);
        final length = ByteData.sublistView(Uint8List.fromList(lengthBytes))
            .getUint64(0, Endian.big);
        if (pathLength == 0 ||
            pathLength > _maximumPathBytes ||
            length > _maximumTotalBytes ||
            total + length > _maximumTotalBytes) {
          throw const FormatException(
              'Receipt archive entry exceeds configured safety limits.');
        }
        final path = utf8.decode(
          await _readExact(input, pathLength),
          allowMalformed: false,
        );
        _validateRelativePath(path);
        if (!seen.add(path)) {
          throw const FormatException(
              'Receipt archive contains a duplicate path.');
        }
        await _skipExact(input, length);
        total += length;
        count++;
      }

      if (total != expectedTotalBytes ||
          await input.position() != await input.length()) {
        throw const FormatException(
            'Receipt archive total bytes or trailing data is invalid.');
      }
      return (count, total);
    } finally {
      await input.close();
    }
  }

  void _validateRelativePath(String path) {
    if (path.isEmpty ||
        path.startsWith('/') ||
        path.startsWith('\\') ||
        path.contains('\u0000') ||
        RegExp(r'^[A-Za-z]:').hasMatch(path) ||
        path.contains('\\')) {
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

  Future<void> _skipExact(RandomAccessFile input, int count) async {
    final start = await input.position();
    final end = start + count;
    if (end < start || end > await input.length()) {
      throw const FormatException('Receipt archive file payload is truncated.');
    }
    await input.setPosition(end);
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
    final result = await _sha256.hash(value.codeUnits);
    return result.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

  bool _overlaps(String a, String b) {
    final left = p.normalize(p.absolute(a));
    final right = p.normalize(p.absolute(b));
    return left == right || p.isWithin(left, right) || p.isWithin(right, left);
  }
}
