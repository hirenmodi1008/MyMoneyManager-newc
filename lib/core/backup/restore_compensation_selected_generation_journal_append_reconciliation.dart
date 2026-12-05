import 'package:cryptography/cryptography.dart';

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_journal_append_preparation.dart';
import 'restore_compensation_selected_generation_journal_commit_gate.dart';
import 'restore_compensation_transaction_protocol.dart';

enum SelectedGenerationJournalAppendReconciliationStatus {
  appendNotObserved,
  appendObservedAndVerified,
  requiresManualReview,
  journalUnavailable,
}

/// Read-only reconciliation outcome. It never retries an append or advances
/// the transaction. Only the exact six-snapshot expected journal is verified.
class SelectedGenerationJournalAppendReconciliation {
  const SelectedGenerationJournalAppendReconciliation({
    required this.status,
    required this.observedSnapshotCount,
    required this.detailCode,
  });

  final SelectedGenerationJournalAppendReconciliationStatus status;
  final int? observedSnapshotCount;
  final String detailCode;

  bool get appendObservedAndVerified =>
      status ==
      SelectedGenerationJournalAppendReconciliationStatus
          .appendObservedAndVerified;
  bool get appendNotObserved =>
      status ==
      SelectedGenerationJournalAppendReconciliationStatus.appendNotObserved;
  bool get requiresManualReview =>
      status ==
          SelectedGenerationJournalAppendReconciliationStatus
              .requiresManualReview ||
      status ==
          SelectedGenerationJournalAppendReconciliationStatus
              .journalUnavailable;
  bool get mayAutomaticallyRetry => false;
  bool get canInstallSelectedGeneration => false;
  bool get canReplaceCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Reconciles an interrupted/uncertain journal append using only durable
/// journal snapshots. No filesystem operation other than journal read occurs.
class RestoreCompensationSelectedGenerationJournalAppendReconciler {
  final Sha256 _sha256 = Sha256();

  Future<SelectedGenerationJournalAppendReconciliation> reconcile({
    required SelectedGenerationJournalCommitAuthorization authorization,
    required SelectedGenerationJournalAppendPreparation preparation,
    required NativeDurableCompensationTransactionJournalStore journalStore,
  }) async {
    _validateInputs(authorization, preparation, journalStore);

    final authorizationCanonical = [
      authorization.profileId,
      authorization.transactionFileName,
      'COMMIT INSTALLATION JOURNAL ${authorization.profileId}',
      authorization.expectedSnapshotCount.toString(),
      authorization.expectedPreviousSnapshotSha256,
      authorization.proposedInFlightSnapshotSha256,
      authorization.evidenceBindingSha256,
    ].join('\n');
    if (await _digest(authorizationCanonical) !=
        authorization.authorizationDigest) {
      throw StateError('Journal append authorization digest is invalid.');
    }

    late final List<CompensationTransactionJournal> snapshots;
    try {
      snapshots = await journalStore.readSnapshots();
    } catch (_) {
      return const SelectedGenerationJournalAppendReconciliation(
        status: SelectedGenerationJournalAppendReconciliationStatus
            .journalUnavailable,
        observedSnapshotCount: null,
        detailCode: 'JOURNAL_READ_OR_PARSE_UNAVAILABLE',
      );
    }

    if (snapshots.length == 5) {
      final previous = snapshots.last.encode();
      final digest = await _digest(previous);
      if (previous == preparation.expectedPreviousSnapshot &&
          digest == authorization.expectedPreviousSnapshotSha256 &&
          digest == preparation.expectedPreviousSnapshotSha256) {
        return const SelectedGenerationJournalAppendReconciliation(
          status: SelectedGenerationJournalAppendReconciliationStatus
              .appendNotObserved,
          observedSnapshotCount: 5,
          detailCode: 'EXPECTED_APPEND_NOT_PRESENT',
        );
      }
      return SelectedGenerationJournalAppendReconciliation(
        status: SelectedGenerationJournalAppendReconciliationStatus
            .requiresManualReview,
        observedSnapshotCount: snapshots.length,
        detailCode: 'FIVE_RECORD_JOURNAL_HEAD_MISMATCH',
      );
    }

    if (snapshots.length == 6) {
      final previous = snapshots[4].encode();
      final latest = snapshots[5].encode();
      final previousDigest = await _digest(previous);
      final latestDigest = await _digest(latest);
      final expectedIntent = CompensationTransactionJournal.decode(
        preparation.proposedInFlightSnapshot,
      );
      final observed = snapshots[5];

      final exactAppend = previous == preparation.expectedPreviousSnapshot &&
          previousDigest == authorization.expectedPreviousSnapshotSha256 &&
          previousDigest == preparation.expectedPreviousSnapshotSha256 &&
          latest == preparation.proposedInFlightSnapshot &&
          latestDigest == authorization.proposedInFlightSnapshotSha256 &&
          latestDigest == preparation.proposedInFlightSnapshotSha256 &&
          observed.profileId.value == authorization.profileId &&
          observed.markerPath == snapshots[4].markerPath &&
          observed.markerDigest == snapshots[4].markerDigest &&
          observed.choice == snapshots[4].choice &&
          observed.phase ==
              CompensationTransactionPhase.liveReceiptsPreserved &&
          observed.inFlightOperation ==
              CompensationTransactionOperation.installSelectedReceipts &&
          observed.completedOperations.length == 2 &&
          observed.completedOperations.join('|') ==
              expectedIntent.completedOperations.join('|');

      if (exactAppend) {
        return const SelectedGenerationJournalAppendReconciliation(
          status: SelectedGenerationJournalAppendReconciliationStatus
              .appendObservedAndVerified,
          observedSnapshotCount: 6,
          detailCode: 'EXPECTED_APPEND_PRESENT_AND_VERIFIED',
        );
      }
      return const SelectedGenerationJournalAppendReconciliation(
        status: SelectedGenerationJournalAppendReconciliationStatus
            .requiresManualReview,
        observedSnapshotCount: 6,
        detailCode: 'SIX_RECORD_JOURNAL_DOES_NOT_MATCH_EXPECTED_APPEND',
      );
    }

    return SelectedGenerationJournalAppendReconciliation(
      status: SelectedGenerationJournalAppendReconciliationStatus
          .requiresManualReview,
      observedSnapshotCount: snapshots.length,
      detailCode: 'UNEXPECTED_JOURNAL_SNAPSHOT_COUNT',
    );
  }

  void _validateInputs(
    SelectedGenerationJournalCommitAuthorization authorization,
    SelectedGenerationJournalAppendPreparation preparation,
    NativeDurableCompensationTransactionJournalStore journalStore,
  ) {
    if (!authorization.authorizesOnlyJournalAppend ||
        authorization.appendPerformed ||
        authorization.canInstallSelectedGeneration ||
        authorization.canReplaceCanonicalFiles ||
        authorization.canRollback ||
        authorization.canUnlockProfile ||
        authorization.canDeleteArtifacts ||
        authorization.expectedSnapshotCount != 5 ||
        preparation.expectedSnapshotCount != 5 ||
        authorization.transactionFileName != journalStore.transactionFileName ||
        authorization.transactionFileName != preparation.transactionFileName ||
        authorization.profileId != preparation.profileId ||
        authorization.expectedPreviousSnapshotSha256 !=
            preparation.expectedPreviousSnapshotSha256 ||
        authorization.proposedInFlightSnapshotSha256 !=
            preparation.proposedInFlightSnapshotSha256 ||
        authorization.evidenceBindingSha256 !=
            preparation.evidenceBindingSha256 ||
        !_isSha256(authorization.expectedPreviousSnapshotSha256) ||
        !_isSha256(authorization.proposedInFlightSnapshotSha256) ||
        !_isSha256(authorization.evidenceBindingSha256) ||
        !_isSha256(authorization.authorizationDigest)) {
      throw StateError(
          'Journal append reconciliation inputs are not bound together.');
    }
  }

  Future<String> _digest(String value) async {
    final result = await _sha256.hash(value.codeUnits);
    return result.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
}
