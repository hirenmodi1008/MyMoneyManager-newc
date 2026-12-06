import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_receipts_installation_readiness_gate.dart';
import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_transaction_protocol.dart';

/// Explicit, profile-bound approval to prepare a later receipts installer.
/// This token is not permission to mutate canonical files or the journal.
class SelectedReceiptsInstallationApproval {
  const SelectedReceiptsInstallationApproval._({
    required this.profileId,
    required this.transactionFileName,
    required this.journalSnapshotCount,
    required this.journalIntentSha256,
    required this.readinessDigest,
    required this.extractionDirectoryPath,
    required this.receiptManifestSha256,
    required this.approvalDigest,
  });

  final String profileId;
  final String transactionFileName;
  final int journalSnapshotCount;
  final String journalIntentSha256;
  final String readinessDigest;
  final String extractionDirectoryPath;
  final String receiptManifestSha256;
  final String approvalDigest;

  bool get approvesOnlyInstallerPreparation => true;
  bool get canInstallReceipts => false;
  bool get canReplaceCanonicalReceiptDirectory => false;
  bool get canInstallDatabase => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Requires a fresh typed phrase and a read-back of the exact authorized
/// journal head. No files or journal records are written by this gate.
class RestoreCompensationSelectedReceiptsInstallationApprovalGate {
  final Sha256 _sha256 = Sha256();

  String requiredPhrase(String profileId) =>
      'APPROVE SELECTED RECEIPTS INSTALLATION $profileId';

  Future<SelectedReceiptsInstallationApproval> approve({
    required SelectedReceiptsInstallationReadinessReport readiness,
    required SelectedGenerationInstallationTransactionPlan plan,
    required NativeDurableCompensationTransactionJournalStore journalStore,
    required String typedConfirmation,
    required bool acknowledgeInstallationRisk,
  }) async {
    final profileId = plan.profileId.value;
    final phrase = requiredPhrase(profileId);
    if (!acknowledgeInstallationRisk ||
        typedConfirmation != phrase ||
        !readiness.readyForSeparateInstallationAuthorization ||
        readiness.canInstallReceipts ||
        readiness.canReplaceCanonicalReceiptDirectory ||
        readiness.canInstallDatabase ||
        readiness.canAppendJournal ||
        readiness.canRollback ||
        readiness.canUnlockProfile ||
        readiness.canDeleteArtifacts ||
        readiness.profileId != profileId ||
        readiness.transactionFileName != plan.transactionFileName ||
        readiness.journalSnapshotCount != 6 ||
        readiness.receiptFileCount < 0 ||
        readiness.receiptTotalBytes < 0 ||
        !_isSha256(readiness.journalIntentSha256) ||
        !_isSha256(readiness.authorizationSha256) ||
        !_isSha256(readiness.preparationSha256) ||
        !_isSha256(readiness.extractionSha256) ||
        !_isSha256(readiness.durabilityEvidenceSha256) ||
        !_isSha256(readiness.receiptManifestSha256) ||
        !_isSha256(readiness.readinessDigest) ||
        journalStore.transactionFileName != plan.transactionFileName ||
        plan.journalSnapshotCount != 5) {
      throw StateError(
          'Explicit receipts installation approval requirements are not satisfied.');
    }

    final extracted =
        p.normalize(p.absolute(readiness.extractionDirectoryPath));
    final readinessCanonical = [
      profileId,
      plan.transactionFileName,
      '6',
      readiness.journalIntentSha256,
      readiness.authorizationSha256,
      readiness.preparationSha256,
      readiness.extractionSha256,
      readiness.durabilityEvidenceSha256,
      extracted,
      readiness.receiptFileCount.toString(),
      readiness.receiptTotalBytes.toString(),
      readiness.receiptManifestSha256,
    ].join('\n');
    if (await _digest(readinessCanonical) != readiness.readinessDigest) {
      throw StateError('Receipts readiness digest is invalid.');
    }

    if (await FileSystemEntity.type(extracted, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw StateError(
          'Approved extracted receipts directory is missing or unsafe.');
    }
    final manifest = await _manifest(Directory(extracted));
    if (manifest.$1 != readiness.receiptFileCount ||
        manifest.$2 != readiness.receiptTotalBytes ||
        manifest.$3 != readiness.receiptManifestSha256) {
      throw StateError(
          'Extracted receipts changed after readiness verification.');
    }

    final snapshots = await journalStore.readSnapshots();
    if (snapshots.length != 6) {
      throw StateError(
          'Native journal is not at the exact six-snapshot receipts-intent boundary.');
    }
    final latest = snapshots.last;
    final latestEncoded = latest.encode();
    final latestDigest = await _digest(latestEncoded);
    if (latestDigest != readiness.journalIntentSha256 ||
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
      throw StateError(
          'Native journal head changed or no longer matches the approved receipts intent.');
    }

    final canonical = [
      profileId,
      plan.transactionFileName,
      'APPROVE SELECTED RECEIPTS INSTALLATION $profileId',
      '6',
      latestDigest,
      readiness.readinessDigest,
      extracted,
      readiness.receiptManifestSha256,
    ].join('\n');
    return SelectedReceiptsInstallationApproval._(
      profileId: profileId,
      transactionFileName: plan.transactionFileName,
      journalSnapshotCount: 6,
      journalIntentSha256: latestDigest,
      readinessDigest: readiness.readinessDigest,
      extractionDirectoryPath: extracted,
      receiptManifestSha256: readiness.receiptManifestSha256,
      approvalDigest: await _digest(canonical),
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
          throw StateError(
              'Extracted receipts contain a symlink or special entry.');
        }
      }
    }
    files.sort((a, b) => p
        .relative(a.path, from: root.path)
        .compareTo(p.relative(b.path, from: root.path)));
    if (files.length > 10000) {
      throw StateError('Extracted receipts exceed the file-count limit.');
    }
    final sink = _sha256.newHashSink();
    for (final file in files) {
      final relative = p.relative(file.path, from: root.path);
      final length = await file.length();
      total += length;
      if (total > 2 * 1024 * 1024 * 1024) {
        throw StateError('Extracted receipts exceed the byte limit.');
      }
      final fileSink = _sha256.newHashSink();
      await for (final chunk in file.openRead()) {
        fileSink.add(chunk);
      }
      fileSink.close();
      final fileDigest = _hex((await fileSink.hash()).bytes);
      sink.add(utf8.encode('$relative\u0000$length\u0000$fileDigest\n'));
    }
    sink.close();
    return (files.length, total, _hex((await sink.hash()).bytes));
  }

  Future<String> _digest(String value) async =>
      _hex((await _sha256.hash(value.codeUnits)).bytes);

  String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
}
