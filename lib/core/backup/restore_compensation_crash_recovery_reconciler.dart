import '../profiles/profile_id.dart';
import 'restore_compensation_generation_authenticator.dart';
import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_transaction_protocol.dart';

enum CrashRecoveryReconciliationStatus {
  blocked,
  manualReviewRequired,
  authenticatedCandidatesAvailable,
}

class CrashRecoveryReconciliationReport {
  const CrashRecoveryReconciliationReport({
    required this.status,
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.latestPhase,
    required this.inFlightOperation,
    required this.authenticatedChoices,
    required this.stagingState,
    required this.reasons,
  });

  final CrashRecoveryReconciliationStatus status;
  final ProfileId profileId;
  final String markerPath;
  final String markerDigest;
  final CompensationTransactionPhase? latestPhase;
  final CompensationTransactionOperation? inFlightOperation;
  final List<CompensationGenerationKind> authenticatedChoices;
  final StagedPromotionRecoveryState stagingState;
  final List<String> reasons;

  bool get canExecuteRecovery => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
  bool get requiresManualReview => true;
}

/// Read-only reconciliation of transaction journal history, native staging
/// observations and cryptographic generation reports. It never infers success
/// from file names, never retries a native operation, and never unlocks.
class RestoreCompensationCrashRecoveryReconciler {
  CrashRecoveryReconciliationReport reconcile({
    required ProfileId expectedProfileId,
    required String expectedMarkerPath,
    required String expectedMarkerDigest,
    required List<CompensationTransactionJournal> journalSnapshots,
    required List<CompensationGenerationAuthentication> candidates,
    required StagedPromotionRecoveryReport stagingReport,
  }) {
    final reasons = <String>[];
    if (expectedMarkerPath.trim().isEmpty ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedMarkerDigest)) {
      throw ArgumentError('Expected marker identity is invalid.');
    }
    if (journalSnapshots.isEmpty) {
      return _report(
        status: CrashRecoveryReconciliationStatus.blocked,
        profileId: expectedProfileId,
        markerPath: expectedMarkerPath,
        markerDigest: expectedMarkerDigest,
        stagingReport: stagingReport,
        reasons: const ['No transaction journal snapshots are available.'],
      );
    }

    for (var index = 0; index < journalSnapshots.length; index++) {
      final current = journalSnapshots[index];
      if (current.profileId != expectedProfileId ||
          current.markerPath != expectedMarkerPath ||
          current.markerDigest != expectedMarkerDigest) {
        reasons.add(
            'A transaction snapshot is not bound to the expected profile and marker.');
        break;
      }
      if (index > 0) {
        final previous = journalSnapshots[index - 1];
        final priorOps = previous.completedOperations;
        final currentOps = current.completedOperations;
        final isPrefix = currentOps.length >= priorOps.length &&
            List.generate(priorOps.length, (i) => currentOps[i] == priorOps[i])
                .every((value) => value);
        if (!isPrefix) {
          reasons
              .add('Transaction operation history moved backwards or changed.');
          break;
        }
        if (previous.inFlightOperation != null) {
          final resolvedByCompletion = current.inFlightOperation == null &&
              currentOps.length == priorOps.length + 1 &&
              currentOps.last == previous.inFlightOperation;
          final preservedForManualReview = current.phase ==
                  CompensationTransactionPhase.manualRecoveryRequired &&
              current.inFlightOperation == previous.inFlightOperation;
          if (!resolvedByCompletion && !preservedForManualReview) {
            reasons.add(
                'An in-flight operation disappeared or changed without a valid completion record.');
            break;
          }
        }
      }
    }

    final latest = journalSnapshots.last;
    if (latest.phase == CompensationTransactionPhase.manualRecoveryRequired) {
      reasons
          .add('The transaction journal explicitly requires manual recovery.');
    }
    if (latest.inFlightOperation != null) {
      reasons.add(
          'An operation was in flight at interruption; its side effects are uncertain.');
    }
    if (stagingReport.state != StagedPromotionRecoveryState.sourceOnly &&
        stagingReport.state != StagedPromotionRecoveryState.destinationOnly) {
      reasons.add(
          'Staging filesystem state is ambiguous, unsafe, or unavailable.');
    }

    final candidateKinds = <CompensationGenerationKind>{};
    for (final candidate in candidates) {
      if (candidate.profileId != expectedProfileId ||
          candidate.markerDigest != expectedMarkerDigest ||
          !candidateKinds.add(candidate.kind)) {
        reasons.add(
            'Cryptographic candidate reports are duplicated or bound to another identity.');
        break;
      }
    }
    if (candidateKinds.length != 2) {
      reasons.add(
          'Both live and preserved-current generation reports are required.');
    }
    final authenticated = candidates
        .where((candidate) =>
            candidate.profileId == expectedProfileId &&
            candidate.markerDigest == expectedMarkerDigest &&
            candidate.fullyAuthenticated)
        .map((candidate) => candidate.kind)
        .toSet()
        .toList(growable: false);

    final status = reasons.isNotEmpty
        ? CrashRecoveryReconciliationStatus.manualReviewRequired
        : authenticated.isEmpty
            ? CrashRecoveryReconciliationStatus.blocked
            : CrashRecoveryReconciliationStatus
                .authenticatedCandidatesAvailable;

    if (authenticated.isEmpty) {
      reasons
          .add('No cryptographically authenticated generation is available.');
    } else {
      reasons.add(
          'Authenticated candidates are evidence only; explicit choice and a separate execution protocol are still required.');
    }

    return _report(
      status: status,
      profileId: expectedProfileId,
      markerPath: expectedMarkerPath,
      markerDigest: expectedMarkerDigest,
      latestPhase: latest.phase,
      inFlightOperation: latest.inFlightOperation,
      authenticatedChoices: authenticated,
      stagingReport: stagingReport,
      reasons: reasons,
    );
  }

  CrashRecoveryReconciliationReport _report({
    required CrashRecoveryReconciliationStatus status,
    required ProfileId profileId,
    required String markerPath,
    required String markerDigest,
    CompensationTransactionPhase? latestPhase,
    CompensationTransactionOperation? inFlightOperation,
    List<CompensationGenerationKind> authenticatedChoices = const [],
    required StagedPromotionRecoveryReport stagingReport,
    required List<String> reasons,
  }) =>
      CrashRecoveryReconciliationReport(
        status: status,
        profileId: profileId,
        markerPath: markerPath,
        markerDigest: markerDigest,
        latestPhase: latestPhase,
        inFlightOperation: inFlightOperation,
        authenticatedChoices: List.unmodifiable(authenticatedChoices),
        stagingState: stagingReport.state,
        reasons: List.unmodifiable(reasons),
      );
}
