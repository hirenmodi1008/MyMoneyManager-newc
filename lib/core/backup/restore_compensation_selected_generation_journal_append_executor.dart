import 'package:cryptography/cryptography.dart';

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_journal_append_preparation.dart';
import 'restore_compensation_selected_generation_journal_commit_gate.dart';
import 'restore_compensation_transaction_protocol.dart';

enum SelectedGenerationJournalAppendStatus {
  appendedAndReadBackVerified,
  appendOutcomeUncertain,
}

/// Result of the single append attempt. Even a verified append authorizes no
/// installation, canonical replacement, rollback, unlock, or cleanup.
class SelectedGenerationJournalAppendResult {
  const SelectedGenerationJournalAppendResult({
    required this.status,
    required this.snapshotCount,
    required this.detailCode,
  });

  final SelectedGenerationJournalAppendStatus status;
  final int? snapshotCount;
  final String detailCode;

  bool get appendAttempted => true;
  bool get appendAndReadBackVerified =>
      status ==
      SelectedGenerationJournalAppendStatus.appendedAndReadBackVerified;
  bool get canInstallSelectedGeneration => false;
  bool get canReplaceCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Performs exactly one native durable append of the already-authorized
/// installSelectedReceipts write-ahead intent. It never runs the operation.
class RestoreCompensationSelectedGenerationJournalAppendExecutor {
  final Sha256 _sha256 = Sha256();

  Future<SelectedGenerationJournalAppendResult> execute({
    required SelectedGenerationJournalCommitAuthorization authorization,
    required SelectedGenerationJournalAppendPreparation preparation,
    required NativeDurableCompensationTransactionJournalStore journalStore,
  }) async {
    final authorizationCanonical =
        _validateAuthorization(authorization, preparation, journalStore);
    if (await _digest(authorizationCanonical) !=
        authorization.authorizationDigest) {
      throw StateError('Journal append authorization digest is invalid.');
    }

    final snapshots = await journalStore.readSnapshots();
    if (snapshots.length != authorization.expectedSnapshotCount ||
        snapshots.length != preparation.expectedSnapshotCount ||
        snapshots.length != 5) {
      throw StateError(
          'Journal head changed; the authorized append cannot be replayed.');
    }

    final previous = snapshots.last;
    final previousEncoded = previous.encode();
    final previousDigest = await _digest(previousEncoded);
    if (previousEncoded != preparation.expectedPreviousSnapshot ||
        previousDigest != authorization.expectedPreviousSnapshotSha256 ||
        previousDigest != preparation.expectedPreviousSnapshotSha256 ||
        previous.profileId.value != authorization.profileId ||
        previous.phase != CompensationTransactionPhase.liveReceiptsPreserved ||
        previous.inFlightOperation != null ||
        previous.completedOperations.length != 2 ||
        previous.completedOperations[0] !=
            CompensationTransactionOperation.preserveLiveDatabase ||
        previous.completedOperations[1] !=
            CompensationTransactionOperation.preserveLiveReceipts) {
      throw StateError(
          'Journal head no longer matches the authorized preservation boundary.');
    }

    final proposed = CompensationTransactionJournal.decode(
      preparation.proposedInFlightSnapshot,
    );
    final expected = previous.begin(
      CompensationTransactionOperation.installSelectedReceipts,
    );
    final proposedEncoded = proposed.encode();
    final proposedDigest = await _digest(proposedEncoded);
    if (proposedEncoded != preparation.proposedInFlightSnapshot ||
        proposedEncoded != expected.encode() ||
        proposedDigest != authorization.proposedInFlightSnapshotSha256 ||
        proposedDigest != preparation.proposedInFlightSnapshotSha256 ||
        proposed.profileId != previous.profileId ||
        proposed.markerPath != previous.markerPath ||
        proposed.markerDigest != previous.markerDigest ||
        proposed.choice != previous.choice ||
        proposed.phase != CompensationTransactionPhase.liveReceiptsPreserved ||
        proposed.inFlightOperation !=
            CompensationTransactionOperation.installSelectedReceipts ||
        proposed.completedOperations.length != 2) {
      throw StateError(
          'Proposed journal intent is not the exact next installation intent.');
    }

    // From this point onward the outcome may be ambiguous if the platform
    // reports an error after writing. Never retry automatically.
    try {
      await journalStore.appendDurablyIfHeadMatches(
        journal: proposed,
        expectedPreviousSnapshot: previousEncoded,
      );
    } catch (_) {
      return const SelectedGenerationJournalAppendResult(
        status: SelectedGenerationJournalAppendStatus.appendOutcomeUncertain,
        snapshotCount: null,
        detailCode: 'NATIVE_APPEND_RESULT_UNCERTAIN',
      );
    }

    try {
      final readBack = await journalStore.readSnapshots();
      if (readBack.length != 6 ||
          readBack.last.encode() != proposedEncoded ||
          readBack[4].encode() != previousEncoded ||
          readBack.last.phase !=
              CompensationTransactionPhase.liveReceiptsPreserved ||
          readBack.last.inFlightOperation !=
              CompensationTransactionOperation.installSelectedReceipts ||
          readBack.last.completedOperations.length != 2 ||
          readBack.last.profileId.value != authorization.profileId) {
        return SelectedGenerationJournalAppendResult(
          status: SelectedGenerationJournalAppendStatus.appendOutcomeUncertain,
          snapshotCount: readBack.length,
          detailCode: 'NATIVE_APPEND_READBACK_MISMATCH',
        );
      }
      return const SelectedGenerationJournalAppendResult(
        status:
            SelectedGenerationJournalAppendStatus.appendedAndReadBackVerified,
        snapshotCount: 6,
        detailCode: 'APPEND_READBACK_VERIFIED',
      );
    } catch (_) {
      return const SelectedGenerationJournalAppendResult(
        status: SelectedGenerationJournalAppendStatus.appendOutcomeUncertain,
        snapshotCount: null,
        detailCode: 'NATIVE_APPEND_READBACK_UNAVAILABLE',
      );
    }
  }

  String _validateAuthorization(
    SelectedGenerationJournalCommitAuthorization authorization,
    SelectedGenerationJournalAppendPreparation preparation,
    NativeDurableCompensationTransactionJournalStore journalStore,
  ) {
    final expectedPhrase =
        'COMMIT INSTALLATION JOURNAL ${authorization.profileId}';
    final canonical = [
      authorization.profileId,
      authorization.transactionFileName,
      expectedPhrase,
      authorization.expectedSnapshotCount.toString(),
      authorization.expectedPreviousSnapshotSha256,
      authorization.proposedInFlightSnapshotSha256,
      authorization.evidenceBindingSha256,
    ].join('\n');

    if (!authorization.authorizesOnlyJournalAppend ||
        authorization.appendPerformed ||
        authorization.canInstallSelectedGeneration ||
        authorization.canReplaceCanonicalFiles ||
        authorization.canRollback ||
        authorization.canUnlockProfile ||
        authorization.canDeleteArtifacts ||
        authorization.expectedSnapshotCount != 5 ||
        authorization.transactionFileName != journalStore.transactionFileName ||
        authorization.profileId != preparation.profileId ||
        authorization.transactionFileName != preparation.transactionFileName ||
        authorization.expectedSnapshotCount !=
            preparation.expectedSnapshotCount ||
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
          'Journal append authorization or preparation is invalid.');
    }
    return canonical;
  }

  Future<String> _digest(String value) async {
    final result = await _sha256.hash(value.codeUnits);
    return result.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
}
