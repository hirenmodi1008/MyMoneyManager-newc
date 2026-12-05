import 'package:cryptography/cryptography.dart';

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_evidence_binding.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_transaction_protocol.dart';

/// A read-back-verified append proposal. It is not a persisted journal entry.
class SelectedGenerationJournalAppendPreparation {
  const SelectedGenerationJournalAppendPreparation({
    required this.profileId,
    required this.transactionFileName,
    required this.expectedSnapshotCount,
    required this.expectedPreviousSnapshot,
    required this.expectedPreviousSnapshotSha256,
    required this.proposedInFlightSnapshot,
    required this.proposedInFlightSnapshotSha256,
    required this.evidenceBindingSha256,
  });

  final String profileId;
  final String transactionFileName;
  final int expectedSnapshotCount;
  final String expectedPreviousSnapshot;
  final String expectedPreviousSnapshotSha256;
  final String proposedInFlightSnapshot;
  final String proposedInFlightSnapshotSha256;
  final String evidenceBindingSha256;

  bool get appendPerformed => false;
  bool get canInstallSelectedGeneration => false;
  bool get canReplaceCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Reads the native durable journal again and checks that it is still exactly
/// the preservation history bound by the previous milestone. It then returns
/// the next write-ahead intent as a proposal only. No journal bytes are written.
class RestoreCompensationSelectedGenerationJournalAppendPreparer {
  final Sha256 _sha256 = Sha256();

  Future<SelectedGenerationJournalAppendPreparation> prepare({
    required SelectedGenerationInstallationTransactionPlan plan,
    required SelectedGenerationInstallationEvidenceBinding binding,
    required NativeDurableCompensationTransactionJournalStore journalStore,
  }) async {
    if (journalStore.transactionFileName != plan.transactionFileName ||
        binding.transactionFileName != plan.transactionFileName ||
        binding.profileId != plan.profileId.value ||
        binding.markerPath != plan.markerPath ||
        binding.markerDigest != plan.markerDigest ||
        binding.explicitChoice != plan.choice ||
        binding.preservationPlanSha256 != plan.preservationPlanSha256 ||
        binding.transactionPlanSha256 != plan.transactionPlanSha256 ||
        binding.journalSnapshotCount != 5 ||
        binding.journalPhase !=
            CompensationTransactionPhase.liveReceiptsPreserved ||
        binding.stagedDatabaseSha256.isEmpty ||
        binding.stagedReceiptArchiveSha256.isEmpty) {
      throw StateError(
          'Evidence binding does not match the selected installation plan or native journal.');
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
      throw StateError('Evidence binding digest is invalid.');
    }

    final snapshots = await journalStore.readSnapshots();
    if (snapshots.length != binding.journalSnapshotCount) {
      throw StateError(
          'Native journal snapshot count changed after evidence binding.');
    }
    final latest = snapshots.last;
    _validateLatest(plan, latest);
    final previousEncoded = latest.encode();
    final previousDigest = await _digest(previousEncoded);
    if (previousDigest != binding.latestJournalDigest) {
      throw StateError(
          'Native journal latest snapshot changed after evidence binding.');
    }

    final proposed = latest.begin(
      CompensationTransactionOperation.installSelectedReceipts,
    );
    final proposedEncoded = proposed.encode();
    final proposedDigest = await _digest(proposedEncoded);
    if (proposedEncoded != binding.nextJournalIntent ||
        proposedDigest != binding.nextJournalIntentDigest ||
        proposed.inFlightOperation !=
            CompensationTransactionOperation.installSelectedReceipts ||
        proposed.phase != CompensationTransactionPhase.liveReceiptsPreserved) {
      throw StateError(
          'Proposed write-ahead intent differs from the bound installation step.');
    }

    return SelectedGenerationJournalAppendPreparation(
      profileId: plan.profileId.value,
      transactionFileName: plan.transactionFileName,
      expectedSnapshotCount: snapshots.length,
      expectedPreviousSnapshot: previousEncoded,
      expectedPreviousSnapshotSha256: previousDigest,
      proposedInFlightSnapshot: proposedEncoded,
      proposedInFlightSnapshotSha256: proposedDigest,
      evidenceBindingSha256: binding.bindingDigest,
    );
  }

  void _validateLatest(
    SelectedGenerationInstallationTransactionPlan plan,
    CompensationTransactionJournal latest,
  ) {
    const expected = [
      CompensationTransactionOperation.preserveLiveDatabase,
      CompensationTransactionOperation.preserveLiveReceipts,
    ];
    if (latest.profileId != plan.profileId ||
        latest.markerPath != plan.markerPath ||
        latest.markerDigest != plan.markerDigest ||
        latest.choice != plan.choice ||
        latest.phase != CompensationTransactionPhase.liveReceiptsPreserved ||
        latest.inFlightOperation != null ||
        latest.completedOperations.length != expected.length) {
      throw StateError(
          'Native journal is not at the completed preservation boundary.');
    }
    for (var i = 0; i < expected.length; i++) {
      if (latest.completedOperations[i] != expected[i]) {
        throw StateError(
            'Native journal completed-operation history is unexpected.');
      }
    }
  }

  Future<String> _digest(String value) async {
    final result = await _sha256.hash(value.codeUnits);
    return result.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
