import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_evidence_binding.dart';
import 'restore_compensation_selected_generation_final_integrity_verifier.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_generation_journal_append_preparation.dart';
import 'restore_compensation_transaction_protocol.dart';

/// A short-lived authorization to append exactly one write-ahead intent.
/// It does not perform the append and cannot authorize installation.
class SelectedGenerationJournalCommitAuthorization {
  const SelectedGenerationJournalCommitAuthorization._({
    required this.profileId,
    required this.transactionFileName,
    required this.expectedSnapshotCount,
    required this.expectedPreviousSnapshotSha256,
    required this.proposedInFlightSnapshotSha256,
    required this.evidenceBindingSha256,
    required this.authorizationDigest,
  });

  final String profileId;
  final String transactionFileName;
  final int expectedSnapshotCount;
  final String expectedPreviousSnapshotSha256;
  final String proposedInFlightSnapshotSha256;
  final String evidenceBindingSha256;
  final String authorizationDigest;

  bool get authorizesOnlyJournalAppend => true;
  bool get appendPerformed => false;
  bool get canInstallSelectedGeneration => false;
  bool get canReplaceCanonicalFiles => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Last-moment, read-only gate before the first installation write-ahead
/// journal append. Rechecks the exact native journal head and both staged
/// files, then returns a profile-bound authorization for that append only.
class RestoreCompensationSelectedGenerationJournalCommitGate {
  final Sha256 _sha256 = Sha256();

  Future<SelectedGenerationJournalCommitAuthorization> authorize({
    required SelectedGenerationInstallationTransactionPlan plan,
    required SelectedGenerationInstallationEvidenceBinding binding,
    required SelectedGenerationJournalAppendPreparation preparation,
    required SelectedGenerationFinalIntegrityReport integrity,
    required NativeDurableCompensationTransactionJournalStore journalStore,
    required String typedConfirmation,
    required bool riskAcknowledged,
  }) async {
    final expectedPhrase =
        'COMMIT INSTALLATION JOURNAL ${plan.profileId.value}';
    if (!riskAcknowledged ||
        typedConfirmation != expectedPhrase ||
        journalStore.transactionFileName != plan.transactionFileName ||
        preparation.profileId != plan.profileId.value ||
        preparation.transactionFileName != plan.transactionFileName ||
        preparation.expectedSnapshotCount != 5 ||
        preparation.evidenceBindingSha256 != binding.bindingDigest ||
        binding.profileId != plan.profileId.value ||
        binding.markerPath != plan.markerPath ||
        binding.markerDigest != plan.markerDigest ||
        binding.transactionFileName != plan.transactionFileName ||
        binding.explicitChoice != plan.choice ||
        binding.preservationPlanSha256 != plan.preservationPlanSha256 ||
        binding.transactionPlanSha256 != plan.transactionPlanSha256 ||
        binding.journalPhase !=
            CompensationTransactionPhase.liveReceiptsPreserved ||
        binding.journalSnapshotCount != 5 ||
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
        integrity.nativeStagingDirectoryPath != binding.stagingDirectoryPath ||
        binding.stagedDatabaseLength != plan.sourceFingerprint.databaseLength ||
        binding.stagedDatabaseSha256 != plan.sourceFingerprint.databaseSha256) {
      throw StateError(
          'Explicit confirmation or profile-bound journal evidence is invalid.');
    }

    await _validateBindingDigest(binding);
    await _verifyStagedFile(
      path: binding.stagedDatabasePath,
      expectedLength: binding.stagedDatabaseLength,
      expectedSha256: binding.stagedDatabaseSha256,
      stagingRoot: binding.stagingDirectoryPath,
    );
    await _verifyStagedFile(
      path: binding.stagedReceiptArchivePath,
      expectedLength: binding.stagedReceiptArchiveLength,
      expectedSha256: binding.stagedReceiptArchiveSha256,
      stagingRoot: binding.stagingDirectoryPath,
    );

    if (_overlaps(
            binding.stagingDirectoryPath, binding.canonicalDatabasePath) ||
        _overlaps(binding.stagingDirectoryPath,
            binding.canonicalReceiptDirectoryPath) ||
        binding.selectedSourceDatabasePath !=
            p.normalize(p.absolute(plan.sourceDatabasePath)) ||
        binding.selectedSourceReceiptDirectoryPath !=
            p.normalize(p.absolute(plan.sourceReceiptDirectoryPath))) {
      throw StateError(
          'Staging, canonical, and selected source paths are not safely separated.');
    }

    final snapshots = await journalStore.readSnapshots();
    if (snapshots.length != preparation.expectedSnapshotCount ||
        snapshots.length != binding.journalSnapshotCount) {
      throw StateError(
          'Native journal snapshot count changed before commit authorization.');
    }
    final latest = snapshots.last;
    final previousEncoded = latest.encode();
    final previousDigest = await _digest(previousEncoded);
    if (previousEncoded != preparation.expectedPreviousSnapshot ||
        previousDigest != preparation.expectedPreviousSnapshotSha256 ||
        previousDigest != binding.latestJournalDigest ||
        latest.profileId.value != plan.profileId.value ||
        latest.markerPath != plan.markerPath ||
        latest.markerDigest != plan.markerDigest ||
        latest.choice != plan.choice ||
        latest.phase != CompensationTransactionPhase.liveReceiptsPreserved ||
        latest.inFlightOperation != null ||
        latest.completedOperations.length != 2 ||
        latest.completedOperations[0] !=
            CompensationTransactionOperation.preserveLiveDatabase ||
        latest.completedOperations[1] !=
            CompensationTransactionOperation.preserveLiveReceipts) {
      throw StateError(
          'Native journal head changed or is not the expected preservation boundary.');
    }

    final proposed = latest.begin(
      CompensationTransactionOperation.installSelectedReceipts,
    );
    final proposedEncoded = proposed.encode();
    final proposedDigest = await _digest(proposedEncoded);
    final decodedProposal = CompensationTransactionJournal.decode(
        preparation.proposedInFlightSnapshot);
    if (proposedEncoded != preparation.proposedInFlightSnapshot ||
        proposedDigest != preparation.proposedInFlightSnapshotSha256 ||
        proposedDigest != binding.nextJournalIntentDigest ||
        decodedProposal.inFlightOperation !=
            CompensationTransactionOperation.installSelectedReceipts ||
        decodedProposal.phase !=
            CompensationTransactionPhase.liveReceiptsPreserved) {
      throw StateError(
          'The proposed write-ahead journal record is not the exact next transaction state.');
    }

    final authorizationCanonical = [
      plan.profileId.value,
      plan.transactionFileName,
      '$expectedPhrase',
      preparation.expectedSnapshotCount.toString(),
      previousDigest,
      proposedDigest,
      binding.bindingDigest,
    ].join('\n');
    final authorizationDigest = await _digest(authorizationCanonical);

    return SelectedGenerationJournalCommitAuthorization._(
      profileId: plan.profileId.value,
      transactionFileName: plan.transactionFileName,
      expectedSnapshotCount: snapshots.length,
      expectedPreviousSnapshotSha256: previousDigest,
      proposedInFlightSnapshotSha256: proposedDigest,
      evidenceBindingSha256: binding.bindingDigest,
      authorizationDigest: authorizationDigest,
    );
  }

  Future<void> _validateBindingDigest(
    SelectedGenerationInstallationEvidenceBinding binding,
  ) async {
    final canonical = [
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
    if (await _digest(canonical) != binding.bindingDigest) {
      throw StateError(
          'Evidence binding digest changed before journal commit.');
    }
  }

  Future<void> _verifyStagedFile({
    required String path,
    required int expectedLength,
    required String expectedSha256,
    required String stagingRoot,
  }) async {
    final root = p.normalize(p.absolute(stagingRoot));
    final normalized = p.normalize(p.absolute(path));
    if (p.dirname(normalized) != root ||
        expectedLength < 0 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedSha256)) {
      throw StateError('Staged artifact path or fingerprint is invalid.');
    }
    if (await FileSystemEntity.type(root, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(normalized, followLinks: false) !=
            FileSystemEntityType.file) {
      throw FileSystemException(
          'Staging directory or artifact is not a regular filesystem entry.',
          normalized);
    }
    final file = File(normalized);
    final length = await file.length();
    if (length != expectedLength) {
      throw StateError('Staged artifact length changed before journal commit.');
    }
    final sink = _sha256.newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    final actual = _hex((await sink.hash()).bytes);
    if (actual != expectedSha256) {
      throw StateError(
          'Staged artifact SHA-256 changed before journal commit.');
    }
  }

  bool _overlaps(String first, String second) {
    final a = p.normalize(p.absolute(first));
    final b = p.normalize(p.absolute(second));
    return a == b || p.isWithin(a, b) || p.isWithin(b, a);
  }

  Future<String> _digest(String value) async {
    final digest = await _sha256.hash(value.codeUnits);
    return _hex(digest.bytes);
  }

  String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
