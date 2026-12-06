import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_evidence_binding.dart';
import 'restore_compensation_selected_generation_final_integrity_verifier.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_generation_journal_append_preparation.dart';
import 'restore_compensation_selected_generation_journal_append_reconciliation.dart';
import 'restore_compensation_selected_generation_journal_commit_gate.dart';
import 'restore_compensation_transaction_protocol.dart';

/// Profile-bound permission to proceed to a separately implemented receipts
/// installation step. It is not permission to perform that step.
class SelectedReceiptsInstallationExecutionAuthorization {
  const SelectedReceiptsInstallationExecutionAuthorization._({
    required this.profileId,
    required this.transactionFileName,
    required this.journalSnapshotCount,
    required this.journalIntentSha256,
    required this.evidenceBindingSha256,
    required this.finalIntegrityEvidenceSha256,
    required this.stagedReceiptArchivePath,
    required this.stagedReceiptArchiveLength,
    required this.stagedReceiptArchiveSha256,
    required this.stagedDatabasePath,
    required this.stagedDatabaseLength,
    required this.stagedDatabaseSha256,
    required this.authorizationDigest,
  });

  final String profileId;
  final String transactionFileName;
  final int journalSnapshotCount;
  final String journalIntentSha256;
  final String evidenceBindingSha256;
  final String finalIntegrityEvidenceSha256;
  final String stagedReceiptArchivePath;
  final int stagedReceiptArchiveLength;
  final String stagedReceiptArchiveSha256;
  final String stagedDatabasePath;
  final int stagedDatabaseLength;
  final String stagedDatabaseSha256;
  final String authorizationDigest;

  bool get authorizesOnlyReceiptsStepPreparation => true;
  bool get canInstallReceipts => false;
  bool get canInstallDatabase => false;
  bool get canReplaceCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Requires a verified append read-back, fresh typed user confirmation,
/// current integrity evidence, and a matching six-snapshot native journal.
/// It produces a preparation-only authorization; it performs no install.
class RestoreCompensationSelectedReceiptsInstallationAuthorizationGate {
  final Sha256 _sha256 = Sha256();

  String requiredPhrase(String profileId) =>
      'AUTHORIZE SELECTED RECEIPTS STEP $profileId';

  Future<SelectedReceiptsInstallationExecutionAuthorization> authorize({
    required SelectedGenerationJournalCommitAuthorization journalAuthorization,
    required SelectedGenerationJournalAppendPreparation preparation,
    required SelectedGenerationJournalAppendReconciliation reconciliation,
    required SelectedGenerationInstallationTransactionPlan plan,
    required SelectedGenerationInstallationEvidenceBinding binding,
    required SelectedGenerationFinalIntegrityReport integrity,
    required NativeDurableCompensationTransactionJournalStore journalStore,
    required String typedConfirmation,
    required bool acknowledgeInstallationRisk,
  }) async {
    final phrase = requiredPhrase(plan.profileId.value);
    if (!acknowledgeInstallationRisk ||
        typedConfirmation != phrase ||
        !reconciliation.appendObservedAndVerified ||
        reconciliation.requiresManualReview ||
        reconciliation.mayAutomaticallyRetry ||
        reconciliation.observedSnapshotCount != 6 ||
        journalStore.transactionFileName != plan.transactionFileName ||
        journalAuthorization.profileId != plan.profileId.value ||
        journalAuthorization.transactionFileName != plan.transactionFileName ||
        preparation.profileId != plan.profileId.value ||
        preparation.transactionFileName != plan.transactionFileName ||
        preparation.expectedSnapshotCount != 5 ||
        binding.profileId != plan.profileId.value ||
        binding.transactionFileName != plan.transactionFileName ||
        binding.markerPath != plan.markerPath ||
        binding.markerDigest != plan.markerDigest ||
        binding.explicitChoice != plan.choice ||
        binding.preservationPlanSha256 != plan.preservationPlanSha256 ||
        binding.transactionPlanSha256 != plan.transactionPlanSha256 ||
        binding.journalSnapshotCount != 5 ||
        binding.journalPhase !=
            CompensationTransactionPhase.liveReceiptsPreserved ||
        preparation.evidenceBindingSha256 != binding.bindingDigest ||
        journalAuthorization.evidenceBindingSha256 != binding.bindingDigest ||
        integrity.status != SelectedGenerationIntegrityStatus.verified ||
        integrity.profileId != plan.profileId.value ||
        integrity.transactionPlanSha256 != plan.transactionPlanSha256 ||
        integrity.evidenceDigest != binding.finalIntegrityEvidenceDigest ||
        !integrity.canonicalPathsResolved ||
        !integrity.selectedSourceDatabaseVerified ||
        !integrity.selectedSourceReceiptsVerified ||
        !integrity.stagedDatabaseVerified ||
        !integrity.stagedReceiptArchiveVerified ||
        !integrity.stagedArtifactsIsolated ||
        integrity.stagedDatabasePath != binding.stagedDatabasePath ||
        integrity.stagedReceiptArchivePath !=
            binding.stagedReceiptArchivePath ||
        integrity.stagedDatabaseLength != binding.stagedDatabaseLength ||
        integrity.stagedDatabaseSha256 != binding.stagedDatabaseSha256 ||
        integrity.stagedReceiptArchiveLength !=
            binding.stagedReceiptArchiveLength ||
        integrity.stagedReceiptArchiveSha256 !=
            binding.stagedReceiptArchiveSha256 ||
        integrity.nativeStagingDirectoryPath != binding.stagingDirectoryPath) {
      throw StateError(
          'Verified append, profile evidence, or explicit receipts-step confirmation is missing.');
    }

    await _verifyAuthorizationDigests(
      journalAuthorization: journalAuthorization,
      preparation: preparation,
      binding: binding,
      plan: plan,
    );
    _validateIntegrityEvidenceDigest(integrity);
    await _verifyStagedArtifact(
      path: integrity.stagedReceiptArchivePath,
      expectedLength: integrity.stagedReceiptArchiveLength,
      expectedSha256: integrity.stagedReceiptArchiveSha256,
      stagingRoot: integrity.nativeStagingDirectoryPath,
    );
    await _verifyStagedArtifact(
      path: integrity.stagedDatabasePath,
      expectedLength: integrity.stagedDatabaseLength,
      expectedSha256: integrity.stagedDatabaseSha256,
      stagingRoot: integrity.nativeStagingDirectoryPath,
    );

    if (p.normalize(p.absolute(integrity.selectedSourceDatabasePath)) !=
            p.normalize(p.absolute(plan.sourceDatabasePath)) ||
        p.normalize(p.absolute(integrity.selectedSourceReceiptDirectoryPath)) !=
            p.normalize(p.absolute(plan.sourceReceiptDirectoryPath)) ||
        _overlaps(integrity.nativeStagingDirectoryPath,
            integrity.canonicalDatabasePath) ||
        _overlaps(integrity.nativeStagingDirectoryPath,
            integrity.canonicalReceiptDirectoryPath)) {
      throw StateError(
          'Source, staging, and canonical path identities are not safely separated.');
    }

    final snapshots = await journalStore.readSnapshots();
    if (snapshots.length != 6) {
      throw StateError(
          'Native journal is not at the exact six-snapshot installation-intent boundary.');
    }
    final previous = snapshots[4];
    final latest = snapshots[5];
    final previousEncoded = previous.encode();
    final latestEncoded = latest.encode();
    final previousDigest = await _digest(previousEncoded);
    final latestDigest = await _digest(latestEncoded);
    final proposed = CompensationTransactionJournal.decode(
      preparation.proposedInFlightSnapshot,
    );
    if (previousEncoded != preparation.expectedPreviousSnapshot ||
        previousDigest != journalAuthorization.expectedPreviousSnapshotSha256 ||
        previousDigest != binding.latestJournalDigest ||
        latestEncoded != preparation.proposedInFlightSnapshot ||
        latestDigest != journalAuthorization.proposedInFlightSnapshotSha256 ||
        latestDigest != binding.nextJournalIntentDigest ||
        latest.profileId.value != plan.profileId.value ||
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
            CompensationTransactionOperation.preserveLiveReceipts ||
        proposed.encode() != latestEncoded) {
      throw StateError(
          'Native journal changed or does not contain the exact authorized receipts intent.');
    }

    final canonical = [
      plan.profileId.value,
      plan.transactionFileName,
      'AUTHORIZE SELECTED RECEIPTS STEP ${plan.profileId.value}',
      '6',
      latestDigest,
      binding.bindingDigest,
      integrity.evidenceDigest,
      integrity.stagedReceiptArchivePath,
      integrity.stagedReceiptArchiveLength.toString(),
      integrity.stagedReceiptArchiveSha256,
      integrity.stagedDatabasePath,
      integrity.stagedDatabaseLength.toString(),
      integrity.stagedDatabaseSha256,
    ].join('\n');
    final authorizationDigest = await _digest(canonical);

    return SelectedReceiptsInstallationExecutionAuthorization._(
      profileId: plan.profileId.value,
      transactionFileName: plan.transactionFileName,
      journalSnapshotCount: 6,
      journalIntentSha256: latestDigest,
      evidenceBindingSha256: binding.bindingDigest,
      finalIntegrityEvidenceSha256: integrity.evidenceDigest,
      stagedReceiptArchivePath: integrity.stagedReceiptArchivePath,
      stagedReceiptArchiveLength: integrity.stagedReceiptArchiveLength,
      stagedReceiptArchiveSha256: integrity.stagedReceiptArchiveSha256,
      stagedDatabasePath: integrity.stagedDatabasePath,
      stagedDatabaseLength: integrity.stagedDatabaseLength,
      stagedDatabaseSha256: integrity.stagedDatabaseSha256,
      authorizationDigest: authorizationDigest,
    );
  }

  Future<void> _verifyAuthorizationDigests({
    required SelectedGenerationJournalCommitAuthorization journalAuthorization,
    required SelectedGenerationJournalAppendPreparation preparation,
    required SelectedGenerationInstallationEvidenceBinding binding,
    required SelectedGenerationInstallationTransactionPlan plan,
  }) async {
    final journalCanonical = [
      plan.profileId.value,
      plan.transactionFileName,
      'COMMIT INSTALLATION JOURNAL ${plan.profileId.value}',
      preparation.expectedSnapshotCount.toString(),
      preparation.expectedPreviousSnapshotSha256,
      preparation.proposedInFlightSnapshotSha256,
      binding.bindingDigest,
    ].join('\n');
    if (await _digest(journalCanonical) !=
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
  }

  void _validateIntegrityEvidenceDigest(
    SelectedGenerationFinalIntegrityReport integrity,
  ) {
    // The report's canonical digest also includes source database facts and
    // receipt inventory facts, which are not all exposed as separate fields.
    // Preserve and bind the exact verifier-produced digest rather than
    // manufacturing a different canonical representation here.
    if (!_isSha256(integrity.evidenceDigest)) {
      throw StateError('Final integrity evidence digest is invalid.');
    }
  }

  Future<void> _verifyStagedArtifact({
    required String path,
    required int expectedLength,
    required String expectedSha256,
    required String stagingRoot,
  }) async {
    final root = p.normalize(p.absolute(stagingRoot));
    final normalized = p.normalize(p.absolute(path));
    if (p.dirname(normalized) != root ||
        expectedLength < 0 ||
        !_isSha256(expectedSha256) ||
        await FileSystemEntity.type(root, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(normalized, followLinks: false) !=
            FileSystemEntityType.file) {
      throw StateError('Staged artifact path or entry type is invalid.');
    }
    final file = File(normalized);
    if (await file.length() != expectedLength) {
      throw StateError(
          'Staged artifact length changed before receipts-step authorization.');
    }
    final sink = _sha256.newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    final digest = await sink.hash();
    final actual = digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    if (actual != expectedSha256) {
      throw StateError(
          'Staged artifact digest changed before receipts-step authorization.');
    }
  }

  bool _overlaps(String a, String b) {
    final left = p.normalize(p.absolute(a));
    final right = p.normalize(p.absolute(b));
    return left == right || p.isWithin(left, right) || p.isWithin(right, left);
  }

  bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

  Future<String> _digest(String value) async {
    final result = await _sha256.hash(value.codeUnits);
    return result.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}
