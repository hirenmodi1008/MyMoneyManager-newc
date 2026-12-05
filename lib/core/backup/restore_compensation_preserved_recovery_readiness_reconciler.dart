import 'package:path/path.dart' as p;

import 'restore_compensation_live_generation_preservation_executor.dart';
import 'restore_compensation_preserved_artifact_authenticator.dart';
import 'restore_compensation_transaction_protocol.dart';
import 'restore_compensation_transaction_preflight.dart';
import 'restore_compensation_two_phase_preservation.dart';

enum PreservedRecoveryReadinessStatus {
  blocked,
  manualReviewRequired,
  preservedArtifactsAuthenticated,
}

class PreservedRecoveryReadinessReport {
  const PreservedRecoveryReadinessReport({
    required this.status,
    required this.profileId,
    required this.transactionFileName,
    required this.planSha256,
    required this.databaseSha256,
    required this.receiptsBundleSha256,
    required this.receiptManifestSha256,
    required this.journalPhase,
    required this.journalSnapshotCount,
    required this.reasons,
  });

  final PreservedRecoveryReadinessStatus status;
  final String profileId;
  final String transactionFileName;
  final String planSha256;
  final String databaseSha256;
  final String receiptsBundleSha256;
  final String receiptManifestSha256;
  final CompensationTransactionPhase? journalPhase;
  final int journalSnapshotCount;
  final List<String> reasons;

  /// This report is evidence only. It cannot authorize installation,
  /// profile unlock, automatic rollback, or artifact cleanup.
  bool get canProceedToSelectedGenerationInstallation => false;
  bool get canExecuteRecovery => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
  bool get requiresManualReview =>
      status !=
      PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated;
}

/// Cross-checks the immutable preservation plan, executor receipt,
/// cryptographic authentication report, and complete native journal history.
///
/// No filesystem operation is performed. A positive report means that the
/// preserved live generation is authenticated evidence, not that recovery is
/// authorized to install another generation.
class RestoreCompensationPreservedRecoveryReadinessReconciler {
  PreservedRecoveryReadinessReport reconcile({
    required RestoreCompensationPreservationPlan plan,
    required PreservedLiveGenerationArtifacts preservedArtifacts,
    required PreservedArtifactAuthenticationReport authentication,
    required List<CompensationTransactionJournal> journalSnapshots,
  }) {
    final reasons = <String>[];
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(plan.planSha256) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(plan.markerDigest) ||
        plan.markerPath.trim().isEmpty ||
        plan.transactionFileName.trim().isEmpty) {
      reasons.add('Immutable preservation plan identity is invalid.');
    }

    if (preservedArtifacts.profileId != plan.profileId.value ||
        preservedArtifacts.transactionFileName != plan.transactionFileName ||
        !_sameFingerprint(
            preservedArtifacts.sourceFingerprint, plan.liveFingerprint)) {
      reasons.add(
          'Preservation executor receipt does not match the immutable live-generation plan.');
    }

    if (!authentication.verified ||
        authentication.profileId != plan.profileId.value ||
        authentication.transactionFileName != plan.transactionFileName ||
        authentication.databaseSha256 != plan.liveFingerprint.databaseSha256 ||
        authentication.databaseLength != plan.liveFingerprint.databaseLength ||
        authentication.receiptFileCount !=
            plan.liveFingerprint.receiptFileCount ||
        authentication.receiptTotalBytes !=
            plan.liveFingerprint.receiptTotalBytes ||
        authentication.receiptManifestSha256 !=
            plan.liveFingerprint.receiptManifestSha256 ||
        authentication.authenticatedAttachmentCount !=
            authentication.authenticatedReceiptCount) {
      reasons.add(
          'Preserved artifact authentication does not match the original live-generation fingerprints.');
    }

    if (preservedArtifacts.databaseSha256 !=
            plan.liveFingerprint.databaseSha256 ||
        preservedArtifacts.databaseLength !=
            plan.liveFingerprint.databaseLength ||
        preservedArtifacts.receiptFileCount !=
            plan.liveFingerprint.receiptFileCount ||
        preservedArtifacts.receiptTotalBytes !=
            plan.liveFingerprint.receiptTotalBytes) {
      reasons.add(
          'Preservation executor output metadata differs from the original live generation.');
    }

    if (_overlap(preservedArtifacts.databasePath,
            preservedArtifacts.receiptsBundlePath) ||
        _overlap(preservedArtifacts.databasePath,
            plan.liveFingerprint.databasePath) ||
        _overlap(preservedArtifacts.databasePath,
            plan.liveFingerprint.receiptDirectoryPath) ||
        _overlap(preservedArtifacts.receiptsBundlePath,
            plan.liveFingerprint.databasePath) ||
        _overlap(preservedArtifacts.receiptsBundlePath,
            plan.liveFingerprint.receiptDirectoryPath) ||
        _overlap(authentication.extractedReceiptDirectoryPath,
            plan.liveFingerprint.databasePath) ||
        _overlap(authentication.extractedReceiptDirectoryPath,
            plan.liveFingerprint.receiptDirectoryPath)) {
      reasons.add(
          'Preserved or extracted artifacts overlap canonical source paths.');
    }

    final journalIssue = _validateJournal(plan, journalSnapshots);
    if (journalIssue != null) reasons.add(journalIssue);

    final status = reasons.isEmpty
        ? PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated
        : PreservedRecoveryReadinessStatus.manualReviewRequired;

    if (status ==
        PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated) {
      reasons.add(
          'Live-generation preservation and authentication are reconciled. This is evidence only; selected-generation installation still requires a separate authorization and implementation.');
    }

    return PreservedRecoveryReadinessReport(
      status: status,
      profileId: plan.profileId.value,
      transactionFileName: plan.transactionFileName,
      planSha256: plan.planSha256,
      databaseSha256: preservedArtifacts.databaseSha256,
      receiptsBundleSha256: preservedArtifacts.receiptsBundleSha256,
      receiptManifestSha256: authentication.receiptManifestSha256,
      journalPhase:
          journalSnapshots.isEmpty ? null : journalSnapshots.last.phase,
      journalSnapshotCount: journalSnapshots.length,
      reasons: List.unmodifiable(reasons),
    );
  }

  String? _validateJournal(
    RestoreCompensationPreservationPlan plan,
    List<CompensationTransactionJournal> snapshots,
  ) {
    if (snapshots.length != 5) {
      return 'Expected five durable journal snapshots for two write-ahead preservation operations.';
    }
    const expectedPhases = [
      CompensationTransactionPhase.prepared,
      CompensationTransactionPhase.prepared,
      CompensationTransactionPhase.liveDatabasePreserved,
      CompensationTransactionPhase.liveDatabasePreserved,
      CompensationTransactionPhase.liveReceiptsPreserved,
    ];
    const expectedCompleted = [
      0,
      0,
      1,
      1,
      2,
    ];
    const expectedInFlight = [
      null,
      CompensationTransactionOperation.preserveLiveDatabase,
      null,
      CompensationTransactionOperation.preserveLiveReceipts,
      null,
    ];
    const expectedHistory = [
      <CompensationTransactionOperation>[],
      <CompensationTransactionOperation>[],
      [CompensationTransactionOperation.preserveLiveDatabase],
      [CompensationTransactionOperation.preserveLiveDatabase],
      [
        CompensationTransactionOperation.preserveLiveDatabase,
        CompensationTransactionOperation.preserveLiveReceipts,
      ],
    ];

    for (var index = 0; index < snapshots.length; index++) {
      final item = snapshots[index];
      if (item.profileId != plan.profileId ||
          item.markerPath != plan.markerPath ||
          item.markerDigest != plan.markerDigest ||
          item.choice != plan.choice ||
          item.phase != expectedPhases[index] ||
          item.inFlightOperation != expectedInFlight[index] ||
          item.completedOperations.length != expectedCompleted[index] ||
          !_sameOperations(item.completedOperations, expectedHistory[index])) {
        return 'Transaction journal history is not the exact completed two-operation preservation sequence.';
      }
      if (index > 0) {
        final previous = snapshots[index - 1];
        if (item.completedOperations.length <
            previous.completedOperations.length) {
          return 'Transaction journal completed-operation history moved backwards.';
        }
      }
    }
    return null;
  }

  bool _sameOperations(
    List<CompensationTransactionOperation> left,
    List<CompensationTransactionOperation> right,
  ) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }

  bool _sameFingerprint(
    CompensationArtifactFingerprint a,
    CompensationArtifactFingerprint b,
  ) =>
      a.databasePath == b.databasePath &&
      a.databaseLength == b.databaseLength &&
      a.databaseSha256 == b.databaseSha256 &&
      a.receiptDirectoryPath == b.receiptDirectoryPath &&
      a.receiptFileCount == b.receiptFileCount &&
      a.receiptTotalBytes == b.receiptTotalBytes &&
      a.receiptManifestSha256 == b.receiptManifestSha256;

  bool _overlap(String first, String second) {
    if (first.trim().isEmpty || second.trim().isEmpty) return true;
    final a = p.normalize(p.absolute(first));
    final b = p.normalize(p.absolute(second));
    return a == b || p.isWithin(a, b) || p.isWithin(b, a);
  }
}
