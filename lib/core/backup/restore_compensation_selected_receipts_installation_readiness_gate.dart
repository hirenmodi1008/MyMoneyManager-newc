import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_evidence_binding.dart';
import 'restore_compensation_selected_generation_final_integrity_verifier.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_generation_journal_append_preparation.dart';
import 'restore_compensation_selected_generation_journal_commit_gate.dart';
import 'restore_compensation_selected_receipts_archive_extraction_stager.dart';
import 'restore_compensation_selected_receipts_installation_authorization_gate.dart';
import 'restore_compensation_selected_receipts_installation_transaction_preparation.dart';
import 'restore_compensation_selected_receipts_native_durability_verifier.dart';
import 'restore_compensation_transaction_protocol.dart';

/// Immutable proof that the receipts inputs are ready for a later, separately
/// authorized installation protocol. It grants no filesystem or journal write.
class SelectedReceiptsInstallationReadinessReport {
  const SelectedReceiptsInstallationReadinessReport({
    required this.profileId,
    required this.transactionFileName,
    required this.journalSnapshotCount,
    required this.journalIntentSha256,
    required this.authorizationSha256,
    required this.preparationSha256,
    required this.extractionSha256,
    required this.durabilityEvidenceSha256,
    required this.extractionDirectoryPath,
    required this.receiptFileCount,
    required this.receiptTotalBytes,
    required this.receiptManifestSha256,
    required this.readinessDigest,
  });

  final String profileId;
  final String transactionFileName;
  final int journalSnapshotCount;
  final String journalIntentSha256;
  final String authorizationSha256;
  final String preparationSha256;
  final String extractionSha256;
  final String durabilityEvidenceSha256;
  final String extractionDirectoryPath;
  final int receiptFileCount;
  final int receiptTotalBytes;
  final String receiptManifestSha256;
  final String readinessDigest;

  bool get readyForSeparateInstallationAuthorization => true;
  bool get canInstallReceipts => false;
  bool get canReplaceCanonicalReceiptDirectory => false;
  bool get canInstallDatabase => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Revalidates every preceding receipts-stage binding and the live native
/// journal head. This gate is read-only and never promotes extracted files.
class RestoreCompensationSelectedReceiptsInstallationReadinessGate {
  final Sha256 _sha256 = Sha256();

  Future<SelectedReceiptsInstallationReadinessReport> verify({
    required SelectedReceiptsInstallationExecutionAuthorization authorization,
    required SelectedGenerationJournalCommitAuthorization journalAuthorization,
    required SelectedGenerationJournalAppendPreparation appendPreparation,
    required SelectedGenerationInstallationTransactionPlan plan,
    required SelectedGenerationInstallationEvidenceBinding binding,
    required SelectedGenerationFinalIntegrityReport integrity,
    required SelectedReceiptsInstallationTransactionPreparation preparation,
    required SelectedReceiptsArchiveExtractionReport extraction,
    required SelectedReceiptsNativeDurabilityReport durability,
    required NativeDurableCompensationTransactionJournalStore journalStore,
  }) async {
    final profileId = plan.profileId.value;
    final root = p.normalize(p.absolute(preparation.stagingDirectoryPath));
    final archive = p.normalize(p.absolute(preparation.stagedArchivePath));
    final canonical =
        p.normalize(p.absolute(preparation.canonicalReceiptDirectoryPath));
    final extracted =
        p.normalize(p.absolute(extraction.extractionDirectoryPath));

    if (journalStore.transactionFileName != plan.transactionFileName ||
        plan.journalSnapshotCount != 5 ||
        authorization.profileId != profileId ||
        authorization.transactionFileName != plan.transactionFileName ||
        authorization.journalSnapshotCount != 6 ||
        appendPreparation.profileId != profileId ||
        appendPreparation.transactionFileName != plan.transactionFileName ||
        appendPreparation.expectedSnapshotCount != 5 ||
        binding.profileId != profileId ||
        binding.transactionFileName != plan.transactionFileName ||
        binding.markerPath != plan.markerPath ||
        binding.markerDigest != plan.markerDigest ||
        binding.explicitChoice != plan.choice ||
        binding.preservationPlanSha256 != plan.preservationPlanSha256 ||
        binding.transactionPlanSha256 != plan.transactionPlanSha256 ||
        integrity.status != SelectedGenerationIntegrityStatus.verified ||
        integrity.profileId != profileId ||
        integrity.transactionPlanSha256 != plan.transactionPlanSha256 ||
        integrity.evidenceDigest != binding.finalIntegrityEvidenceDigest ||
        !integrity.canonicalPathsResolved ||
        !integrity.selectedSourceDatabaseVerified ||
        !integrity.selectedSourceReceiptsVerified ||
        !integrity.stagedDatabaseVerified ||
        !integrity.stagedReceiptArchiveVerified ||
        !integrity.stagedArtifactsIsolated ||
        preparation.profileId != profileId ||
        preparation.transactionFileName != plan.transactionFileName ||
        preparation.transactionPlanSha256 != plan.transactionPlanSha256 ||
        preparation.authorizationSha256 != authorization.authorizationDigest ||
        preparation.journalIntentSha256 != authorization.journalIntentSha256 ||
        preparation.stagedArchiveSha256 !=
            authorization.stagedReceiptArchiveSha256 ||
        preparation.stagedArchiveLength !=
            authorization.stagedReceiptArchiveLength ||
        preparation.stagedArchivePath !=
            authorization.stagedReceiptArchivePath ||
        preparation.expectedArchiveFormat != 'MMMRCPT1' ||
        preparation.expectedArchiveEntryCount < 0 ||
        preparation.expectedArchiveTotalBytes < 0 ||
        preparation.canonicalReceiptDirectoryPath !=
            integrity.canonicalReceiptDirectoryPath ||
        binding.journalSnapshotCount != 5 ||
        binding.journalPhase !=
            CompensationTransactionPhase.liveReceiptsPreserved ||
        binding.canonicalReceiptDirectoryPath !=
            integrity.canonicalReceiptDirectoryPath ||
        binding.stagingDirectoryPath != root ||
        binding.stagedReceiptArchivePath != archive ||
        binding.stagedReceiptArchiveLength != preparation.stagedArchiveLength ||
        binding.stagedReceiptArchiveSha256 != preparation.stagedArchiveSha256 ||
        preparation.stagingDirectoryPath !=
            integrity.nativeStagingDirectoryPath ||
        p.normalize(p.absolute(authorization.stagedReceiptArchivePath)) !=
            archive ||
        p.normalize(p.absolute(authorization.stagedDatabasePath)) !=
            p.normalize(p.absolute(integrity.stagedDatabasePath)) ||
        p.normalize(p.absolute(integrity.stagedReceiptArchivePath)) !=
            archive ||
        integrity.stagedReceiptArchiveLength !=
            preparation.stagedArchiveLength ||
        integrity.stagedReceiptArchiveSha256 !=
            preparation.stagedArchiveSha256 ||
        p.normalize(p.absolute(integrity.stagedDatabasePath)) !=
            p.normalize(p.absolute(authorization.stagedDatabasePath)) ||
        extraction.profileId != profileId ||
        extraction.transactionFileName != plan.transactionFileName ||
        extraction.sourceArchiveSha256 != preparation.stagedArchiveSha256 ||
        extraction.sourceArchiveLength != preparation.stagedArchiveLength ||
        extraction.receiptFileCount != preparation.expectedArchiveEntryCount ||
        extraction.receiptTotalBytes != preparation.expectedArchiveTotalBytes ||
        !extraction.verified ||
        !extraction.isPrivateStagingOnly ||
        durability.profileId != profileId ||
        durability.transactionFileName != plan.transactionFileName ||
        durability.extractionDirectoryPath != extracted ||
        durability.sourceArchiveSha256 != preparation.stagedArchiveSha256 ||
        durability.preparationDigest != preparation.preparationDigest ||
        !durability.fullyDurable ||
        durability.receiptFileCount != extraction.receiptFileCount ||
        durability.receiptTotalBytes != extraction.receiptTotalBytes ||
        durability.receiptManifestSha256 != extraction.receiptManifestSha256 ||
        p.dirname(extracted) != root ||
        p.dirname(archive) != root ||
        _overlaps(root, canonical) ||
        _overlaps(extracted, canonical) ||
        _overlaps(archive, canonical)) {
      throw StateError(
          'Receipts readiness evidence is incomplete or no longer bound to this transaction.');
    }

    await _verifyPreparationDigest(preparation);
    await _verifyBindingDigest(binding);
    await _verifyJournalAuthorizationDigest(
      journalAuthorization,
      appendPreparation,
      binding,
      plan,
    );
    await _verifyReceiptsAuthorizationDigest(
        authorization, binding, integrity, plan);
    await _verifyExtractionDigest(extraction, preparation);
    await _verifyDurabilityDigest(durability, preparation, extraction);

    if (await FileSystemEntity.type(root, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(archive, followLinks: false) !=
            FileSystemEntityType.file ||
        await FileSystemEntity.type(extracted, followLinks: false) !=
            FileSystemEntityType.directory) {
      throw StateError(
          'Private receipts staging entries are missing or have unsafe types.');
    }
    final archiveFacts = await _fileFacts(File(archive));
    if (archiveFacts.$1 != preparation.stagedArchiveLength ||
        archiveFacts.$2 != preparation.stagedArchiveSha256) {
      throw StateError('Staged receipt archive changed after extraction.');
    }
    final manifest = await _manifest(Directory(extracted));
    if (manifest.$1 != extraction.receiptFileCount ||
        manifest.$2 != extraction.receiptTotalBytes ||
        manifest.$3 != extraction.receiptManifestSha256) {
      throw StateError(
          'Extracted receipt tree changed after native durability verification.');
    }

    final snapshots = await journalStore.readSnapshots();
    if (snapshots.length != 6) {
      throw StateError(
          'Native journal is not at the exact six-snapshot receipts-intent boundary.');
    }
    final previous = snapshots[4];
    final latest = snapshots[5];
    final previousDigest = await _digest(previous.encode());
    final latestDigest = await _digest(latest.encode());
    final proposed = CompensationTransactionJournal.decode(
      appendPreparation.proposedInFlightSnapshot,
    );
    if (previous.encode() != appendPreparation.expectedPreviousSnapshot ||
        previousDigest != journalAuthorization.expectedPreviousSnapshotSha256 ||
        previousDigest != binding.latestJournalDigest ||
        latest.encode() != appendPreparation.proposedInFlightSnapshot ||
        latestDigest != journalAuthorization.proposedInFlightSnapshotSha256 ||
        latestDigest != binding.nextJournalIntentDigest ||
        latestDigest != authorization.journalIntentSha256 ||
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
            CompensationTransactionOperation.preserveLiveReceipts ||
        proposed.encode() != latest.encode()) {
      throw StateError(
          'Native journal head no longer matches the authorized receipts installation intent.');
    }

    final readinessCanonical = [
      profileId,
      plan.transactionFileName,
      '6',
      latestDigest,
      authorization.authorizationDigest,
      preparation.preparationDigest,
      extraction.extractionDigest,
      durability.durabilityEvidenceDigest,
      extracted,
      manifest.$1.toString(),
      manifest.$2.toString(),
      manifest.$3,
    ].join('\n');
    return SelectedReceiptsInstallationReadinessReport(
      profileId: profileId,
      transactionFileName: plan.transactionFileName,
      journalSnapshotCount: 6,
      journalIntentSha256: latestDigest,
      authorizationSha256: authorization.authorizationDigest,
      preparationSha256: preparation.preparationDigest,
      extractionSha256: extraction.extractionDigest,
      durabilityEvidenceSha256: durability.durabilityEvidenceDigest,
      extractionDirectoryPath: extracted,
      receiptFileCount: manifest.$1,
      receiptTotalBytes: manifest.$2,
      receiptManifestSha256: manifest.$3,
      readinessDigest: await _digest(readinessCanonical),
    );
  }

  Future<void> _verifyPreparationDigest(
    SelectedReceiptsInstallationTransactionPreparation value,
  ) async {
    final canonical = [
      value.profileId,
      value.transactionFileName,
      value.transactionPlanSha256,
      value.authorizationSha256,
      value.preflightEvidenceSha256,
      value.journalIntentSha256,
      p.normalize(p.absolute(value.stagedArchivePath)),
      value.stagedArchiveLength.toString(),
      value.stagedArchiveSha256,
      value.expectedArchiveFormat,
      value.expectedArchiveEntryCount.toString(),
      value.expectedArchiveTotalBytes.toString(),
      p.normalize(p.absolute(value.canonicalReceiptDirectoryPath)),
      p.normalize(p.absolute(value.stagingDirectoryPath)),
    ].join('\n');
    if (await _digest(canonical) != value.preparationDigest) {
      throw StateError('Receipts transaction preparation digest is invalid.');
    }
  }

  Future<void> _verifyBindingDigest(
      SelectedGenerationInstallationEvidenceBinding b) async {
    final canonical = [
      b.profileId,
      b.markerPath,
      b.markerDigest,
      b.transactionFileName,
      b.explicitChoice.name,
      b.preservationPlanSha256,
      b.transactionPlanSha256,
      b.finalIntegrityEvidenceDigest,
      b.canonicalDatabasePath,
      b.canonicalReceiptDirectoryPath,
      b.selectedSourceDatabasePath,
      b.selectedSourceReceiptDirectoryPath,
      b.stagingDirectoryPath,
      b.stagedDatabasePath,
      '${b.stagedDatabaseLength}',
      b.stagedDatabaseSha256,
      b.stagedReceiptArchivePath,
      '${b.stagedReceiptArchiveLength}',
      b.stagedReceiptArchiveSha256,
      '${b.journalSnapshotCount}',
      b.journalPhase.name,
      b.latestJournalDigest,
      b.nextJournalIntentDigest,
    ].join('\n');
    if (await _digest(canonical) != b.bindingDigest) {
      throw StateError(
          'Selected-generation evidence binding digest is invalid.');
    }
  }

  Future<void> _verifyJournalAuthorizationDigest(
    SelectedGenerationJournalCommitAuthorization a,
    SelectedGenerationJournalAppendPreparation p0,
    SelectedGenerationInstallationEvidenceBinding b,
    SelectedGenerationInstallationTransactionPlan plan,
  ) async {
    final canonical = [
      plan.profileId.value,
      plan.transactionFileName,
      'COMMIT INSTALLATION JOURNAL ${plan.profileId.value}',
      p0.expectedSnapshotCount.toString(),
      p0.expectedPreviousSnapshotSha256,
      p0.proposedInFlightSnapshotSha256,
      b.bindingDigest,
    ].join('\n');
    if (a.profileId != plan.profileId.value ||
        a.transactionFileName != plan.transactionFileName ||
        a.expectedSnapshotCount != 5 ||
        a.evidenceBindingSha256 != b.bindingDigest ||
        await _digest(canonical) != a.authorizationDigest) {
      throw StateError('Original journal commit authorization is invalid.');
    }
  }

  Future<void> _verifyReceiptsAuthorizationDigest(
    SelectedReceiptsInstallationExecutionAuthorization a,
    SelectedGenerationInstallationEvidenceBinding b,
    SelectedGenerationFinalIntegrityReport i,
    SelectedGenerationInstallationTransactionPlan plan,
  ) async {
    final canonical = [
      plan.profileId.value,
      plan.transactionFileName,
      'AUTHORIZE SELECTED RECEIPTS STEP ${plan.profileId.value}',
      '6',
      a.journalIntentSha256,
      b.bindingDigest,
      i.evidenceDigest,
      i.stagedReceiptArchivePath,
      i.stagedReceiptArchiveLength.toString(),
      i.stagedReceiptArchiveSha256,
      i.stagedDatabasePath,
      i.stagedDatabaseLength.toString(),
      i.stagedDatabaseSha256,
    ].join('\n');
    if (a.evidenceBindingSha256 != b.bindingDigest ||
        a.finalIntegrityEvidenceSha256 != i.evidenceDigest ||
        a.stagedReceiptArchivePath != i.stagedReceiptArchivePath ||
        a.stagedReceiptArchiveLength != i.stagedReceiptArchiveLength ||
        a.stagedReceiptArchiveSha256 != i.stagedReceiptArchiveSha256 ||
        a.stagedDatabaseLength != i.stagedDatabaseLength ||
        a.stagedDatabaseSha256 != i.stagedDatabaseSha256 ||
        await _digest(canonical) != a.authorizationDigest) {
      throw StateError(
          'Selected receipts execution authorization digest is invalid.');
    }
  }

  Future<void> _verifyExtractionDigest(
    SelectedReceiptsArchiveExtractionReport e,
    SelectedReceiptsInstallationTransactionPreparation p0,
  ) async {
    final canonical = [
      e.profileId,
      e.transactionFileName,
      p.normalize(p.absolute(e.extractionDirectoryPath)),
      e.receiptFileCount.toString(),
      e.receiptTotalBytes.toString(),
      e.receiptManifestSha256,
      e.sourceArchiveSha256,
      e.sourceArchiveLength.toString(),
      p0.preparationDigest,
    ].join('\n');
    if (await _digest(canonical) != e.extractionDigest) {
      throw StateError('Receipt extraction evidence digest is invalid.');
    }
  }

  Future<void> _verifyDurabilityDigest(
    SelectedReceiptsNativeDurabilityReport d,
    SelectedReceiptsInstallationTransactionPreparation p0,
    SelectedReceiptsArchiveExtractionReport e,
  ) async {
    final canonical = [
      p0.profileId,
      p0.transactionFileName,
      p.normalize(p.absolute(e.extractionDirectoryPath)),
      d.receiptFileCount.toString(),
      d.receiptDirectoryCount.toString(),
      d.receiptTotalBytes.toString(),
      d.receiptManifestSha256,
      'native_files_synced=true',
      'native_directories_synced=true',
      'staging_parent_synced=true',
      p0.stagedArchiveSha256,
      p0.preparationDigest,
      e.extractionDigest,
    ].join('\n');
    if (d.receiptDirectoryCount < 1 ||
        await _digest(canonical) != d.durabilityEvidenceDigest) {
      throw StateError(
          'Native receipts durability evidence digest is invalid.');
    }
  }

  Future<(int, String)> _fileFacts(File file) async {
    final length = await file.length();
    final sink = _sha256.newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    return (length, _hex((await sink.hash()).bytes));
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
              'Extracted receipt tree contains a symlink or special entry.');
        }
      }
    }
    files.sort((a, b) => p
        .relative(a.path, from: root.path)
        .compareTo(p.relative(b.path, from: root.path)));
    if (files.length > 10000)
      throw StateError('Extracted receipt tree exceeds file limit.');
    final sink = _sha256.newHashSink();
    for (final file in files) {
      final relative = p.relative(file.path, from: root.path);
      final length = await file.length();
      total += length;
      if (total > 2 * 1024 * 1024 * 1024)
        throw StateError('Extracted receipt tree exceeds byte limit.');
      final fileFacts = await _fileFacts(file);
      sink.add(utf8.encode('$relative\u0000$length\u0000${fileFacts.$2}\n'));
    }
    sink.close();
    return (files.length, total, _hex((await sink.hash()).bytes));
  }

  Future<String> _digest(String value) async =>
      _hex((await _sha256.hash(value.codeUnits)).bytes);
  String _hex(List<int> bytes) =>
      bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  bool _overlaps(String a, String b) {
    final x = p.normalize(p.absolute(a));
    final y = p.normalize(p.absolute(b));
    return x == y || p.isWithin(x, y) || p.isWithin(y, x);
  }
}
