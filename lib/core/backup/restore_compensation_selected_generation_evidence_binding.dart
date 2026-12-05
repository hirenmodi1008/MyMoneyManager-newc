import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_preserved_recovery_readiness_reconciler.dart';
import 'restore_compensation_generation_decision_planner.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_generation_final_integrity_verifier.dart';
import 'restore_compensation_selected_generation_staging_adapter.dart';
import 'restore_compensation_transaction_protocol.dart';

/// Immutable binding between the selected installation plan, the final
/// filesystem integrity evidence, the isolated staged files, and the exact
/// durable preservation journal history.
class SelectedGenerationInstallationEvidenceBinding {
  const SelectedGenerationInstallationEvidenceBinding({
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.transactionFileName,
    required this.explicitChoice,
    required this.preservationPlanSha256,
    required this.transactionPlanSha256,
    required this.finalIntegrityEvidenceDigest,
    required this.canonicalDatabasePath,
    required this.canonicalReceiptDirectoryPath,
    required this.selectedSourceDatabasePath,
    required this.selectedSourceReceiptDirectoryPath,
    required this.stagingDirectoryPath,
    required this.stagedDatabasePath,
    required this.stagedDatabaseLength,
    required this.stagedDatabaseSha256,
    required this.stagedReceiptArchivePath,
    required this.stagedReceiptArchiveLength,
    required this.stagedReceiptArchiveSha256,
    required this.journalSnapshotCount,
    required this.journalPhase,
    required this.latestJournalDigest,
    required this.nextJournalIntent,
    required this.nextJournalIntentDigest,
    required this.bindingDigest,
  });

  final String profileId;
  final String markerPath;
  final String markerDigest;
  final String transactionFileName;
  final CompensationRecoveryGenerationChoice explicitChoice;
  final String preservationPlanSha256;
  final String transactionPlanSha256;
  final String finalIntegrityEvidenceDigest;
  final String canonicalDatabasePath;
  final String canonicalReceiptDirectoryPath;
  final String selectedSourceDatabasePath;
  final String selectedSourceReceiptDirectoryPath;
  final String stagingDirectoryPath;
  final String stagedDatabasePath;
  final int stagedDatabaseLength;
  final String stagedDatabaseSha256;
  final String stagedReceiptArchivePath;
  final int stagedReceiptArchiveLength;
  final String stagedReceiptArchiveSha256;
  final int journalSnapshotCount;
  final CompensationTransactionPhase journalPhase;
  final String latestJournalDigest;

  /// A write-ahead intent only. It has not been persisted.
  final String nextJournalIntent;
  final String nextJournalIntentDigest;
  final String bindingDigest;

  bool get canAppendJournal => false;
  bool get canInstallSelectedGeneration => false;
  bool get canReplaceCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Creates a deterministic evidence binding. This class performs no file I/O,
/// journal append, canonical mutation, rollback, unlock, or cleanup.
class RestoreCompensationSelectedGenerationEvidenceBinder {
  final Sha256 _sha256 = Sha256();

  Future<SelectedGenerationInstallationEvidenceBinding> bind({
    required SelectedGenerationInstallationTransactionPlan plan,
    required PreservedRecoveryReadinessReport readiness,
    required SelectedGenerationFinalIntegrityReport integrity,
    required List<CompensationTransactionJournal> journalSnapshots,
    required SelectedGenerationStagedArtifact stagedDatabase,
    required SelectedGenerationStagedArtifact stagedReceiptArchive,
    required String nativeStagingDirectoryPath,
  }) async {
    if (readiness.status !=
            PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated ||
        readiness.profileId != plan.profileId.value ||
        readiness.transactionFileName != plan.transactionFileName ||
        readiness.planSha256 != plan.preservationPlanSha256 ||
        readiness.journalPhase !=
            CompensationTransactionPhase.liveReceiptsPreserved ||
        readiness.journalSnapshotCount != 5) {
      throw StateError(
          'Preserved recovery readiness does not match the installation plan.');
    }

    if (integrity.status != SelectedGenerationIntegrityStatus.verified ||
        integrity.profileId != plan.profileId.value ||
        integrity.transactionPlanSha256 != plan.transactionPlanSha256 ||
        !integrity.canonicalPathsResolved ||
        !integrity.selectedSourceDatabaseVerified ||
        !integrity.selectedSourceReceiptsVerified ||
        !integrity.stagedDatabaseVerified ||
        !integrity.stagedReceiptArchiveVerified ||
        !integrity.stagedArtifactsIsolated ||
        !_isDigest(integrity.evidenceDigest)) {
      throw StateError(
          'Final selected-generation integrity evidence is incomplete or mismatched.');
    }

    final stagingRoot = p.normalize(p.absolute(nativeStagingDirectoryPath));
    if (integrity.nativeStagingDirectoryPath != stagingRoot ||
        stagedDatabase.kind != 'selected_database' ||
        stagedReceiptArchive.kind != 'selected_receipt_archive' ||
        p.normalize(p.absolute(stagedDatabase.path)) !=
            integrity.stagedDatabasePath ||
        p.normalize(p.absolute(stagedReceiptArchive.path)) !=
            integrity.stagedReceiptArchivePath ||
        stagedDatabase.length != integrity.stagedDatabaseLength ||
        stagedDatabase.sha256 != integrity.stagedDatabaseSha256 ||
        stagedReceiptArchive.length != integrity.stagedReceiptArchiveLength ||
        stagedReceiptArchive.sha256 != integrity.stagedReceiptArchiveSha256 ||
        p.dirname(integrity.stagedDatabasePath) != stagingRoot ||
        p.dirname(integrity.stagedReceiptArchivePath) != stagingRoot) {
      throw StateError(
          'Staged artifacts do not match the independently verified staging evidence.');
    }

    if (integrity.canonicalDatabasePath !=
            p.normalize(p.absolute(integrity.canonicalDatabasePath)) ||
        integrity.canonicalReceiptDirectoryPath !=
            p.normalize(p.absolute(integrity.canonicalReceiptDirectoryPath)) ||
        _overlaps(stagingRoot, integrity.canonicalDatabasePath) ||
        _overlaps(stagingRoot, integrity.canonicalReceiptDirectoryPath) ||
        integrity.selectedSourceDatabasePath !=
            p.normalize(p.absolute(plan.sourceDatabasePath)) ||
        integrity.selectedSourceReceiptDirectoryPath !=
            p.normalize(p.absolute(plan.sourceReceiptDirectoryPath))) {
      throw StateError(
          'Canonical, source, and staging path identities are not safely separated.');
    }

    _validateJournal(plan, journalSnapshots);
    final latest = journalSnapshots.last;
    final next = latest.begin(
      CompensationTransactionOperation.installSelectedReceipts,
    );
    final latestDigest = await _digest(latest.encode());
    final nextEncoded = next.encode();
    final nextDigest = await _digest(nextEncoded);

    final canonical = [
      plan.profileId.value,
      plan.markerPath,
      plan.markerDigest,
      plan.transactionFileName,
      plan.choice.name,
      plan.preservationPlanSha256,
      plan.transactionPlanSha256,
      integrity.evidenceDigest,
      integrity.canonicalDatabasePath,
      integrity.canonicalReceiptDirectoryPath,
      integrity.selectedSourceDatabasePath,
      integrity.selectedSourceReceiptDirectoryPath,
      stagingRoot,
      integrity.stagedDatabasePath,
      '${integrity.stagedDatabaseLength}',
      integrity.stagedDatabaseSha256,
      integrity.stagedReceiptArchivePath,
      '${integrity.stagedReceiptArchiveLength}',
      integrity.stagedReceiptArchiveSha256,
      '${journalSnapshots.length}',
      latest.phase.name,
      latestDigest,
      nextDigest,
    ].join('\n');
    final bindingDigest = await _digest(canonical);

    return SelectedGenerationInstallationEvidenceBinding(
      profileId: plan.profileId.value,
      markerPath: plan.markerPath,
      markerDigest: plan.markerDigest,
      transactionFileName: plan.transactionFileName,
      explicitChoice: plan.choice,
      preservationPlanSha256: plan.preservationPlanSha256,
      transactionPlanSha256: plan.transactionPlanSha256,
      finalIntegrityEvidenceDigest: integrity.evidenceDigest,
      canonicalDatabasePath: integrity.canonicalDatabasePath,
      canonicalReceiptDirectoryPath: integrity.canonicalReceiptDirectoryPath,
      selectedSourceDatabasePath: integrity.selectedSourceDatabasePath,
      selectedSourceReceiptDirectoryPath:
          integrity.selectedSourceReceiptDirectoryPath,
      stagingDirectoryPath: stagingRoot,
      stagedDatabasePath: integrity.stagedDatabasePath,
      stagedDatabaseLength: integrity.stagedDatabaseLength,
      stagedDatabaseSha256: integrity.stagedDatabaseSha256,
      stagedReceiptArchivePath: integrity.stagedReceiptArchivePath,
      stagedReceiptArchiveLength: integrity.stagedReceiptArchiveLength,
      stagedReceiptArchiveSha256: integrity.stagedReceiptArchiveSha256,
      journalSnapshotCount: journalSnapshots.length,
      journalPhase: latest.phase,
      latestJournalDigest: latestDigest,
      nextJournalIntent: nextEncoded,
      nextJournalIntentDigest: nextDigest,
      bindingDigest: bindingDigest,
    );
  }

  void _validateJournal(
    SelectedGenerationInstallationTransactionPlan plan,
    List<CompensationTransactionJournal> snapshots,
  ) {
    if (snapshots.length != 5 ||
        plan.journalSnapshotCount != 5 ||
        plan.steps.isEmpty ||
        plan.steps.first.operation !=
            CompensationTransactionOperation.installSelectedReceipts) {
      throw StateError(
          'The exact five-snapshot preservation journal and first install step are required.');
    }
    const phases = [
      CompensationTransactionPhase.prepared,
      CompensationTransactionPhase.prepared,
      CompensationTransactionPhase.liveDatabasePreserved,
      CompensationTransactionPhase.liveDatabasePreserved,
      CompensationTransactionPhase.liveReceiptsPreserved,
    ];
    const operations = [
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
    for (var i = 0; i < snapshots.length; i++) {
      final item = snapshots[i];
      if (item.profileId != plan.profileId ||
          item.markerPath != plan.markerPath ||
          item.markerDigest != plan.markerDigest ||
          item.choice != plan.choice ||
          item.phase != phases[i] ||
          item.inFlightOperation != inFlight[i] ||
          !_sameOperations(item.completedOperations, operations[i])) {
        throw StateError(
            'Journal snapshots do not match the exact preservation transaction history.');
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

  bool _isDigest(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

  bool _overlaps(String a, String b) {
    final left = p.normalize(p.absolute(a));
    final right = p.normalize(p.absolute(b));
    return left == right || p.isWithin(left, right) || p.isWithin(right, left);
  }

  Future<String> _digest(String value) async {
    final digest = await _sha256.hash(value.codeUnits);
    return digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
