import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import 'restore_compensation_generation_authenticator.dart';
import 'restore_compensation_generation_decision_planner.dart';
import 'restore_compensation_preserved_recovery_readiness_reconciler.dart';
import 'restore_compensation_selected_generation_installation_gate.dart';
import 'restore_compensation_transaction_preflight.dart';
import 'restore_compensation_transaction_protocol.dart';
import 'restore_compensation_two_phase_preservation.dart';

enum SelectedGenerationInstallationTarget {
  profileReceiptDirectory,
  profileDatabaseFile,
}

class SelectedGenerationInstallationStep {
  const SelectedGenerationInstallationStep({
    required this.operation,
    required this.target,
    required this.description,
  });

  final CompensationTransactionOperation operation;
  final SelectedGenerationInstallationTarget target;
  final String description;
}

/// Immutable plan for a future installation transaction.
///
/// Source paths and fingerprints are evidence only. Destination paths are
/// deliberately not included until a separate platform-backed adapter has
/// validated the app's canonical profile paths and no-replace semantics.
class SelectedGenerationInstallationTransactionPlan {
  const SelectedGenerationInstallationTransactionPlan({
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.transactionFileName,
    required this.preservationPlanSha256,
    required this.transactionPlanSha256,
    required this.choice,
    required this.sourceDatabasePath,
    required this.sourceReceiptDirectoryPath,
    required this.sourceFingerprint,
    required this.journalSnapshotCount,
    required this.steps,
    required this.summary,
  });

  final ProfileId profileId;
  final String markerPath;
  final String markerDigest;
  final String transactionFileName;
  final String preservationPlanSha256;
  final String transactionPlanSha256;
  final CompensationRecoveryGenerationChoice choice;
  final String sourceDatabasePath;
  final String sourceReceiptDirectoryPath;
  final CompensationArtifactFingerprint sourceFingerprint;
  final int journalSnapshotCount;
  final List<SelectedGenerationInstallationStep> steps;
  final String summary;

  bool get canExecute => false;
  bool get canMutateCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Converts a valid installation authorization into an immutable, ordered
/// transaction plan. It does not create a journal, stage files, or mutate data.
class RestoreCompensationSelectedGenerationInstallationProtocol {
  Future<SelectedGenerationInstallationTransactionPlan> prepare({
    required RestoreCompensationPreservationPlan preservationPlan,
    required SelectedGenerationInstallationAuthorization authorization,
    required SelectedGenerationInstallationFreshEvidence freshEvidence,
    required List<CompensationTransactionJournal> journalSnapshots,
  }) async {
    if (!_validAuthorization(preservationPlan, authorization) ||
        !_validReadiness(preservationPlan, freshEvidence.readiness) ||
        !_matchesChoice(preservationPlan, freshEvidence.selectedGeneration) ||
        !freshEvidence.selectedGeneration.fullyAuthenticated) {
      throw StateError(
          'A valid profile-bound installation authorization and fresh selected-generation evidence are required.');
    }

    final sourceFingerprint = _selectedFingerprint(preservationPlan);
    if (!_sameFingerprint(
            sourceFingerprint, freshEvidence.selectedFingerprint) ||
        freshEvidence.selectedGeneration.databasePath !=
            sourceFingerprint.databasePath ||
        freshEvidence.selectedGeneration.receiptDirectoryPath !=
            sourceFingerprint.receiptDirectoryPath) {
      throw StateError(
          'Fresh selected-generation evidence does not match the immutable selected source.');
    }

    _validateJournal(preservationPlan, journalSnapshots);

    final steps = List<SelectedGenerationInstallationStep>.unmodifiable([
      const SelectedGenerationInstallationStep(
        operation: CompensationTransactionOperation.installSelectedReceipts,
        target: SelectedGenerationInstallationTarget.profileReceiptDirectory,
        description:
            'Install the selected, authenticated receipt generation before switching the database.',
      ),
      const SelectedGenerationInstallationStep(
        operation: CompensationTransactionOperation.installSelectedDatabase,
        target: SelectedGenerationInstallationTarget.profileDatabaseFile,
        description:
            'Install the selected database only after receipt installation has been durably journaled.',
      ),
      const SelectedGenerationInstallationStep(
        operation: CompensationTransactionOperation.verifySelectedGeneration,
        target: SelectedGenerationInstallationTarget.profileDatabaseFile,
        description:
            'Reopen and cryptographically verify the installed database and every referenced receipt.',
      ),
    ]);

    final planCanonical = [
      preservationPlan.profileId.value,
      preservationPlan.markerPath,
      preservationPlan.markerDigest,
      preservationPlan.transactionFileName,
      preservationPlan.planSha256,
      authorization.planSha256,
      authorization.choice!.name,
      sourceFingerprint.databasePath,
      sourceFingerprint.databaseLength.toString(),
      sourceFingerprint.databaseSha256,
      sourceFingerprint.receiptDirectoryPath,
      sourceFingerprint.receiptFileCount.toString(),
      sourceFingerprint.receiptTotalBytes.toString(),
      sourceFingerprint.receiptManifestSha256,
      ...steps.map((step) => '${step.operation.name}:${step.target.name}'),
    ].join('\n');
    final digest = (await Sha256().hash(
      planCanonical.codeUnits,
    ))
        .bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();

    return SelectedGenerationInstallationTransactionPlan(
      profileId: preservationPlan.profileId,
      markerPath: preservationPlan.markerPath,
      markerDigest: preservationPlan.markerDigest,
      transactionFileName: preservationPlan.transactionFileName,
      preservationPlanSha256: preservationPlan.planSha256,
      transactionPlanSha256: digest,
      choice: authorization.choice!,
      sourceDatabasePath: sourceFingerprint.databasePath,
      sourceReceiptDirectoryPath: sourceFingerprint.receiptDirectoryPath,
      sourceFingerprint: sourceFingerprint,
      journalSnapshotCount: journalSnapshots.length,
      steps: steps,
      summary:
          'The selected source and three-step operation order are bound to the preservation plan and durable journal. This is a design/preparation artifact only: no staging, canonical replacement, database open, rollback, unlock, or cleanup was performed.',
    );
  }

  bool _validAuthorization(
    RestoreCompensationPreservationPlan plan,
    SelectedGenerationInstallationAuthorization authorization,
  ) =>
      authorization.canPrepareInstallationProtocol &&
      authorization.profileId == plan.profileId &&
      authorization.markerPath == plan.markerPath &&
      authorization.markerDigest == plan.markerDigest &&
      authorization.planSha256 == plan.planSha256 &&
      authorization.choice == plan.choice &&
      authorization.approvedPhrase ==
          'INSTALL SELECTED GENERATION ${plan.profileId.value}';

  bool _validReadiness(
    RestoreCompensationPreservationPlan plan,
    PreservedRecoveryReadinessReport readiness,
  ) =>
      readiness.status ==
          PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated &&
      readiness.profileId == plan.profileId.value &&
      readiness.transactionFileName == plan.transactionFileName &&
      readiness.planSha256 == plan.planSha256 &&
      readiness.journalPhase ==
          CompensationTransactionPhase.liveReceiptsPreserved &&
      readiness.journalSnapshotCount == 5;

  bool _matchesChoice(
    RestoreCompensationPreservationPlan plan,
    CompensationGenerationAuthentication candidate,
  ) {
    final kind = switch (plan.choice) {
      CompensationRecoveryGenerationChoice.liveGeneration =>
        CompensationGenerationKind.liveGeneration,
      CompensationRecoveryGenerationChoice.preservedCurrentGeneration =>
        CompensationGenerationKind.preservedCurrentGeneration,
    };
    return candidate.kind == kind &&
        candidate.profileId == plan.profileId &&
        candidate.markerDigest == plan.markerDigest;
  }

  CompensationArtifactFingerprint _selectedFingerprint(
    RestoreCompensationPreservationPlan plan,
  ) =>
      switch (plan.choice) {
        CompensationRecoveryGenerationChoice.liveGeneration =>
          plan.liveFingerprint,
        CompensationRecoveryGenerationChoice.preservedCurrentGeneration =>
          plan.preservedFingerprint,
      };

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

  void _validateJournal(
    RestoreCompensationPreservationPlan plan,
    List<CompensationTransactionJournal> snapshots,
  ) {
    if (snapshots.length != 5) {
      throw StateError(
          'Exactly five durable preservation journal snapshots are required.');
    }
    const phases = [
      CompensationTransactionPhase.prepared,
      CompensationTransactionPhase.prepared,
      CompensationTransactionPhase.liveDatabasePreserved,
      CompensationTransactionPhase.liveDatabasePreserved,
      CompensationTransactionPhase.liveReceiptsPreserved,
    ];
    const completed = [
      <CompensationTransactionOperation>[],
      <CompensationTransactionOperation>[],
      [CompensationTransactionOperation.preserveLiveDatabase],
      [CompensationTransactionOperation.preserveLiveDatabase],
      [
        CompensationTransactionOperation.preserveLiveDatabase,
        CompensationTransactionOperation.preserveLiveReceipts,
      ],
    ];
    const inFlight = [
      null,
      CompensationTransactionOperation.preserveLiveDatabase,
      null,
      CompensationTransactionOperation.preserveLiveReceipts,
      null,
    ];
    for (var index = 0; index < snapshots.length; index++) {
      final item = snapshots[index];
      if (item.profileId != plan.profileId ||
          item.markerPath != plan.markerPath ||
          item.markerDigest != plan.markerDigest ||
          item.choice != plan.choice ||
          item.phase != phases[index] ||
          item.inFlightOperation != inFlight[index] ||
          !_sameOperations(item.completedOperations, completed[index])) {
        throw StateError(
            'Durable journal is not the exact completed preservation history for this explicit choice.');
      }
    }
  }

  bool _sameOperations(
    List<CompensationTransactionOperation> a,
    List<CompensationTransactionOperation> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
