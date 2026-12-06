import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_receipts_installation_approval_gate.dart';
import 'restore_compensation_selected_receipts_installation_readiness_gate.dart';
import 'restore_compensation_selected_receipts_installation_transaction_preparation.dart';
import 'restore_compensation_transaction_protocol.dart';

/// Immutable, read-only preflight result for a future receipts installer.
class SelectedReceiptsExecutorPreflightReport {
  const SelectedReceiptsExecutorPreflightReport({
    required this.profileId,
    required this.transactionFileName,
    required this.journalSnapshotCount,
    required this.journalIntentSha256,
    required this.approvalDigest,
    required this.preparationDigest,
    required this.extractionDirectoryPath,
    required this.canonicalReceiptDirectoryPath,
    required this.receiptFileCount,
    required this.receiptTotalBytes,
    required this.receiptManifestSha256,
    required this.preflightDigest,
  });

  final String profileId;
  final String transactionFileName;
  final int journalSnapshotCount;
  final String journalIntentSha256;
  final String approvalDigest;
  final String preparationDigest;
  final String extractionDirectoryPath;
  final String canonicalReceiptDirectoryPath;
  final int receiptFileCount;
  final int receiptTotalBytes;
  final String receiptManifestSha256;
  final String preflightDigest;

  bool get preflightVerified => true;
  bool get canInstallReceipts => false;
  bool get canReplaceCanonicalReceiptDirectory => false;
  bool get canInstallDatabase => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Last read-only validation before a separately implemented receipts
/// installer could be considered. This class never performs installation.
class RestoreCompensationSelectedReceiptsExecutorPreflight {
  final Sha256 _sha256 = Sha256();

  Future<SelectedReceiptsExecutorPreflightReport> verify({
    required SelectedReceiptsInstallationApproval approval,
    required SelectedReceiptsInstallationReadinessReport readiness,
    required SelectedReceiptsInstallationTransactionPreparation preparation,
    required SelectedGenerationInstallationTransactionPlan plan,
    required NativeDurableCompensationTransactionJournalStore journalStore,
  }) async {
    final profileId = plan.profileId.value;
    final root = p.normalize(p.absolute(preparation.stagingDirectoryPath));
    final archive = p.normalize(p.absolute(preparation.stagedArchivePath));
    final canonical = p.normalize(
      p.absolute(preparation.canonicalReceiptDirectoryPath),
    );
    final extracted = p.normalize(p.absolute(approval.extractionDirectoryPath));

    if (!approval.approvesOnlyInstallerPreparation ||
        approval.canInstallReceipts ||
        approval.canReplaceCanonicalReceiptDirectory ||
        approval.canInstallDatabase ||
        approval.canAppendJournal ||
        approval.canRollback ||
        approval.canUnlockProfile ||
        approval.canDeleteArtifacts ||
        !readiness.readyForSeparateInstallationAuthorization ||
        readiness.canInstallReceipts ||
        readiness.canReplaceCanonicalReceiptDirectory ||
        readiness.canInstallDatabase ||
        readiness.canAppendJournal ||
        readiness.canRollback ||
        readiness.canUnlockProfile ||
        readiness.canDeleteArtifacts ||
        !preparation.preparationOnly ||
        preparation.canReplaceCanonicalReceiptDirectory ||
        preparation.canInstallDatabase ||
        preparation.canAppendJournal ||
        preparation.canRollback ||
        preparation.canUnlockProfile ||
        preparation.canDeleteArtifacts ||
        approval.profileId != profileId ||
        readiness.profileId != profileId ||
        preparation.profileId != profileId ||
        approval.transactionFileName != plan.transactionFileName ||
        readiness.transactionFileName != plan.transactionFileName ||
        preparation.transactionFileName != plan.transactionFileName ||
        approval.transactionFileName != journalStore.transactionFileName ||
        approval.journalSnapshotCount != 6 ||
        readiness.journalSnapshotCount != 6 ||
        plan.journalSnapshotCount != 5 ||
        approval.journalIntentSha256 != readiness.journalIntentSha256 ||
        approval.readinessDigest != readiness.readinessDigest ||
        approval.receiptManifestSha256 != readiness.receiptManifestSha256 ||
        approval.extractionDirectoryPath != extracted ||
        preparation.transactionPlanSha256 != plan.transactionPlanSha256 ||
        preparation.authorizationSha256 != readiness.authorizationSha256 ||
        preparation.preparationDigest != readiness.preparationSha256 ||
        preparation.journalIntentSha256 != readiness.journalIntentSha256 ||
        preparation.expectedArchiveFormat != 'MMMRCPT1' ||
        preparation.expectedArchiveEntryCount != readiness.receiptFileCount ||
        preparation.expectedArchiveTotalBytes != readiness.receiptTotalBytes ||
        preparation.canonicalReceiptDirectoryPath.isEmpty ||
        preparation.stagingDirectoryPath.isEmpty ||
        p.dirname(archive) != root ||
        p.dirname(extracted) != root ||
        _overlaps(root, canonical) ||
        _overlaps(archive, canonical) ||
        _overlaps(extracted, canonical) ||
        !_isSha256(approval.approvalDigest) ||
        !_isSha256(readiness.readinessDigest) ||
        !_isSha256(preparation.preparationDigest)) {
      throw StateError(
          'Receipts executor preflight inputs are not consistently bound.');
    }

    await _verifyPreparationDigest(preparation);
    await _verifyReadinessDigest(readiness, plan);
    await _verifyApprovalDigest(approval);

    if (await FileSystemEntity.type(root, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(archive, followLinks: false) !=
            FileSystemEntityType.file ||
        await FileSystemEntity.type(extracted, followLinks: false) !=
            FileSystemEntityType.directory) {
      throw StateError(
          'Private staging entries are missing or have unsafe types.');
    }

    final archiveFacts = await _fileFacts(File(archive));
    if (archiveFacts.$1 != preparation.stagedArchiveLength ||
        archiveFacts.$2 != preparation.stagedArchiveSha256) {
      throw StateError('Staged receipt archive changed after preparation.');
    }

    final manifest = await _manifest(Directory(extracted));
    if (manifest.$1 != readiness.receiptFileCount ||
        manifest.$2 != readiness.receiptTotalBytes ||
        manifest.$3 != readiness.receiptManifestSha256) {
      throw StateError(
          'Extracted receipt tree changed after explicit approval.');
    }

    final snapshots = await journalStore.readSnapshots();
    if (snapshots.length != 6) {
      throw StateError(
          'Native journal is not at the exact six-snapshot receipts boundary.');
    }
    final latest = snapshots.last;
    final latestDigest = await _digest(latest.encode());
    if (latestDigest != approval.journalIntentSha256 ||
        latestDigest != readiness.journalIntentSha256 ||
        latest.profileId.value != profileId ||
        latest.markerPath != plan.markerPath ||
        latest.markerDigest != plan.markerDigest ||
        latest.choice != plan.choice ||
        latest.phase != CompensationTransactionPhase.liveReceiptsPreserved ||
        latest.inFlightOperation !=
            CompensationTransactionOperation.installSelectedReceipts ||
        latest.completedOperations.length != 2 ||
        latest.completedOperations[0] !=
            CompensationTransactionOperation.preserveLiveDatabase ||
        latest.completedOperations[1] !=
            CompensationTransactionOperation.preserveLiveReceipts) {
      throw StateError('Native journal head changed after receipts approval.');
    }

    final canonicalEvidence = [
      profileId,
      plan.transactionFileName,
      '6',
      latestDigest,
      approval.approvalDigest,
      preparation.preparationDigest,
      extracted,
      canonical,
      manifest.$1.toString(),
      manifest.$2.toString(),
      manifest.$3,
    ].join('\n');

    return SelectedReceiptsExecutorPreflightReport(
      profileId: profileId,
      transactionFileName: plan.transactionFileName,
      journalSnapshotCount: 6,
      journalIntentSha256: latestDigest,
      approvalDigest: approval.approvalDigest,
      preparationDigest: preparation.preparationDigest,
      extractionDirectoryPath: extracted,
      canonicalReceiptDirectoryPath: canonical,
      receiptFileCount: manifest.$1,
      receiptTotalBytes: manifest.$2,
      receiptManifestSha256: manifest.$3,
      preflightDigest: await _digest(canonicalEvidence),
    );
  }

  Future<void> _verifyPreparationDigest(
    SelectedReceiptsInstallationTransactionPreparation value,
  ) async {
    final canonical = [
      value.profileId,
      value.transactionFileName,
      value.transactionPlanSha256,
      value.authorizationSha256,
      value.preflightEvidenceSha256,
      value.journalIntentSha256,
      p.normalize(p.absolute(value.stagedArchivePath)),
      value.stagedArchiveLength.toString(),
      value.stagedArchiveSha256,
      value.expectedArchiveFormat,
      value.expectedArchiveEntryCount.toString(),
      value.expectedArchiveTotalBytes.toString(),
      p.normalize(p.absolute(value.canonicalReceiptDirectoryPath)),
      p.normalize(p.absolute(value.stagingDirectoryPath)),
    ].join('\n');
    if (await _digest(canonical) != value.preparationDigest) {
      throw StateError('Receipts transaction preparation digest is invalid.');
    }
  }

  Future<void> _verifyReadinessDigest(
    SelectedReceiptsInstallationReadinessReport value,
    SelectedGenerationInstallationTransactionPlan plan,
  ) async {
    final extracted = p.normalize(p.absolute(value.extractionDirectoryPath));
    final canonical = [
      value.profileId,
      plan.transactionFileName,
      '6',
      value.journalIntentSha256,
      value.authorizationSha256,
      value.preparationSha256,
      value.extractionSha256,
      value.durabilityEvidenceSha256,
      extracted,
      value.receiptFileCount.toString(),
      value.receiptTotalBytes.toString(),
      value.receiptManifestSha256,
    ].join('\n');
    if (await _digest(canonical) != value.readinessDigest) {
      throw StateError('Receipts readiness digest is invalid.');
    }
  }

  Future<void> _verifyApprovalDigest(
    SelectedReceiptsInstallationApproval value,
  ) async {
    final canonical = [
      value.profileId,
      value.transactionFileName,
      'APPROVE SELECTED RECEIPTS INSTALLATION ${value.profileId}',
      '6',
      value.journalIntentSha256,
      value.readinessDigest,
      p.normalize(p.absolute(value.extractionDirectoryPath)),
      value.receiptManifestSha256,
    ].join('\n');
    if (await _digest(canonical) != value.approvalDigest) {
      throw StateError(
          'Explicit receipts installation approval digest is invalid.');
    }
  }

  Future<(int, String)> _fileFacts(File file) async {
    final length = await file.length();
    final sink = _sha256.newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    return (length, _hex((await sink.hash()).bytes));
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
      final facts = await _fileFacts(file);
      sink.add(utf8.encode('$relative\u0000$length\u0000${facts.$2}\n'));
    }
    sink.close();
    return (files.length, total, _hex((await sink.hash()).bytes));
  }

  Future<String> _digest(String value) async =>
      _hex((await _sha256.hash(value.codeUnits)).bytes);

  String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

  bool _overlaps(String first, String second) {
    final a = p.normalize(p.absolute(first));
    final b = p.normalize(p.absolute(second));
    return a == b || p.isWithin(a, b) || p.isWithin(b, a);
  }
}
