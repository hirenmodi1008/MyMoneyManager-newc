import 'dart:io';

import 'package:path/path.dart' as p;

import 'restore_compensation_canonical_profile_path_resolver.dart';
import 'restore_compensation_generation_decision_planner.dart';
import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_preserved_recovery_readiness_reconciler.dart';
import 'restore_compensation_selected_generation_evidence_binding.dart';
import 'restore_compensation_selected_generation_final_integrity_verifier.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_generation_staging_adapter.dart';
import 'restore_compensation_selected_receipts_archive_builder.dart';
import 'restore_compensation_selected_receipts_archive_extraction_stager.dart';
import 'restore_compensation_selected_receipts_installation_transaction_preparation.dart';
import 'restore_compensation_selected_receipts_native_durability_verifier.dart';
import 'restore_compensation_transaction_protocol.dart';
import 'restore_generated_name_validator.dart';

/// Evidence from one coherent selected-generation staging pass.
///
/// This report binds the archive producer, staged database/archive, final
/// integrity verifier and exact five-snapshot preservation journal history.
/// It does not authorize canonical installation or any journal mutation.
class SelectedGenerationStagingOrchestrationReport {
  const SelectedGenerationStagingOrchestrationReport._({
    required this.profileId,
    required this.transactionFileName,
    required this.explicitChoice,
    required this.transactionPlanSha256,
    required this.archiveBuild,
    required this.stagedDatabase,
    required this.stagedReceiptArchive,
    required this.finalIntegrity,
    required this.evidenceBinding,
  });

  final String profileId;
  final String transactionFileName;
  final CompensationRecoveryGenerationChoice explicitChoice;
  final String transactionPlanSha256;
  final SelectedReceiptArchiveBuildReport archiveBuild;
  final SelectedGenerationStagedArtifact stagedDatabase;
  final SelectedGenerationStagedArtifact stagedReceiptArchive;
  final SelectedGenerationFinalIntegrityReport finalIntegrity;
  final SelectedGenerationInstallationEvidenceBinding evidenceBinding;

  bool get verified =>
      archiveBuild.verified &&
      finalIntegrity.status == SelectedGenerationIntegrityStatus.verified &&
      evidenceBinding.profileId == profileId &&
      evidenceBinding.transactionFileName == transactionFileName &&
      evidenceBinding.explicitChoice == explicitChoice &&
      evidenceBinding.transactionPlanSha256 == transactionPlanSha256;

  bool get canInstallCanonicalFiles => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Evidence after the extracted receipt tree has been checked and synced by
/// the platform-native file/directory durability bridge.
class SelectedGenerationReceiptsDurabilityOrchestrationReport {
  const SelectedGenerationReceiptsDurabilityOrchestrationReport._({
    required this.profileId,
    required this.transactionFileName,
    required this.transactionPlanSha256,
    required this.extraction,
    required this.durability,
  });

  final String profileId;
  final String transactionFileName;
  final String transactionPlanSha256;
  final SelectedReceiptsArchiveExtractionReport extraction;
  final SelectedReceiptsNativeDurabilityReport durability;

  bool get verified =>
      extraction.verified &&
      durability.fullyDurable &&
      extraction.profileId == profileId &&
      extraction.transactionFileName == transactionFileName &&
      durability.profileId == profileId &&
      durability.transactionFileName == transactionFileName;

  bool get canInstallCanonicalFiles => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Connects selected receipt archive production to the existing selected
/// database/archive staging, final-integrity and evidence-binding components.
///
/// The second phase connects the prepared archive to extraction and native
/// durability verification. Both phases are evidence-only. No API in this
/// class can install canonical files, append a journal, rollback, unlock, or
/// delete artifacts.
class RestoreCompensationSelectedGenerationStagingOrchestrator {
  RestoreCompensationSelectedGenerationStagingOrchestrator({
    required RestoreCompensationNativeCapabilityProbe nativeProbe,
    required RestoreCompensationCanonicalProfilePathResolver pathResolver,
    RestoreCompensationSelectedReceiptsArchiveBuilder? archiveBuilder,
    RestoreCompensationSelectedGenerationStagingAdapter? stagingAdapter,
    RestoreCompensationSelectedGenerationFinalIntegrityVerifier?
        finalIntegrityVerifier,
    RestoreCompensationSelectedGenerationEvidenceBinder? evidenceBinder,
    RestoreCompensationSelectedReceiptsArchiveExtractionStager?
        extractionStager,
    RestoreCompensationSelectedReceiptsNativeDurabilityVerifier?
        durabilityVerifier,
  })  : _nativeProbe = nativeProbe,
        _archiveBuilder =
            archiveBuilder ?? RestoreCompensationSelectedReceiptsArchiveBuilder(),
        _stagingAdapter = stagingAdapter ??
            RestoreCompensationSelectedGenerationStagingAdapter(
              nativeProbe: nativeProbe,
            ),
        _finalIntegrityVerifier = finalIntegrityVerifier ??
            RestoreCompensationSelectedGenerationFinalIntegrityVerifier(
              pathResolver: pathResolver,
            ),
        _evidenceBinder =
            evidenceBinder ?? RestoreCompensationSelectedGenerationEvidenceBinder(),
        _extractionStager = extractionStager ??
            RestoreCompensationSelectedReceiptsArchiveExtractionStager(),
        _durabilityVerifier = durabilityVerifier ??
            RestoreCompensationSelectedReceiptsNativeDurabilityVerifier();

  final RestoreCompensationNativeCapabilityProbe _nativeProbe;
  final RestoreCompensationSelectedReceiptsArchiveBuilder _archiveBuilder;
  final RestoreCompensationSelectedGenerationStagingAdapter _stagingAdapter;
  final RestoreCompensationSelectedGenerationFinalIntegrityVerifier
      _finalIntegrityVerifier;
  final RestoreCompensationSelectedGenerationEvidenceBinder _evidenceBinder;
  final RestoreCompensationSelectedReceiptsArchiveExtractionStager
      _extractionStager;
  final RestoreCompensationSelectedReceiptsNativeDurabilityVerifier
      _durabilityVerifier;

  /// Builds the selected generation's receipt archive, stages both selected
  /// artifacts, verifies source/staged identities and binds the exact journal.
  ///
  /// The five snapshots must be the already authenticated preservation
  /// history ending at liveReceiptsPreserved. This method never appends a
  /// sixth snapshot.
  Future<SelectedGenerationStagingOrchestrationReport> stageAndBind({
    required SelectedGenerationInstallationTransactionPlan plan,
    required PreservedRecoveryReadinessReport readiness,
    required List<CompensationTransactionJournal> journalSnapshots,
    required File selectedDatabase,
    required Directory selectedReceiptDirectory,
    required String stagingToken,
  }) async {
    if (!_safeToken(stagingToken) ||
        p.normalize(p.absolute(selectedDatabase.path)) !=
            p.normalize(p.absolute(plan.sourceDatabasePath)) ||
        p.normalize(p.absolute(selectedReceiptDirectory.path)) !=
            p.normalize(p.absolute(plan.sourceReceiptDirectoryPath)) ||
        readiness.status !=
            PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated ||
        readiness.profileId != plan.profileId.value ||
        readiness.transactionFileName != plan.transactionFileName ||
        readiness.planSha256 != plan.preservationPlanSha256 ||
        readiness.journalPhase !=
            CompensationTransactionPhase.liveReceiptsPreserved ||
        readiness.journalSnapshotCount != 5 ||
        journalSnapshots.length != 5 ||
        journalSnapshots.last.phase !=
            CompensationTransactionPhase.liveReceiptsPreserved ||
        journalSnapshots.last.profileId != plan.profileId ||
        journalSnapshots.last.markerPath != plan.markerPath ||
        journalSnapshots.last.markerDigest != plan.markerDigest ||
        journalSnapshots.last.choice != plan.choice) {
      throw StateError(
        'Selected generation, preservation readiness and five-snapshot journal identity do not agree.',
      );
    }

    final capabilities = await _nativeProbe.inspect();
    if (!capabilities.nativeBridgeAvailable ||
        !capabilities.durableFileSync ||
        !capabilities.durableDirectorySync) {
      throw StateError(
        'Native durable private staging is unavailable; no selected archive was created.',
      );
    }
    final stagingPath = await _nativeProbe.getStagingDirectoryPath();
    if (stagingPath == null || stagingPath.trim().isEmpty) {
      throw StateError('Native private staging directory is unavailable.');
    }
    final stagingRoot = p.normalize(p.absolute(stagingPath));
    if (await FileSystemEntity.type(stagingRoot, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw StateError('Native private staging root is not a real directory.');
    }

    final archiveName = '${stagingToken}_selected_receipts.ready';
    if (!RestoreGeneratedNameValidator.isReadyFileName(
      archiveName,
      maximumStemLength: 120,
    )) {
      throw ArgumentError('Generated selected receipt archive name is invalid.');
    }
    final archiveFile = File(p.join(stagingRoot, archiveName));
    final archiveBuild = await _archiveBuilder.build(
      profileId: plan.profileId.value,
      transactionFileName: plan.transactionFileName,
      selectedReceiptDirectory: selectedReceiptDirectory,
      destinationArchive: archiveFile,
      expectedFingerprint: plan.sourceFingerprint,
    );
    if (archiveBuild.profileId != plan.profileId.value ||
        archiveBuild.transactionFileName != plan.transactionFileName ||
        archiveBuild.sourceReceiptDirectoryPath !=
            p.normalize(p.absolute(plan.sourceReceiptDirectoryPath)) ||
        archiveBuild.receiptFileCount != plan.sourceFingerprint.receiptFileCount ||
        archiveBuild.receiptTotalBytes !=
            plan.sourceFingerprint.receiptTotalBytes ||
        archiveBuild.receiptManifestSha256 !=
            plan.sourceFingerprint.receiptManifestSha256 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(archiveBuild.archiveSha256) ||
        archiveBuild.archiveLength < 12) {
      throw StateError('Selected receipt archive report is not bound to the plan.');
    }

    final staged = await _stagingAdapter.stage(
      plan: plan,
      selectedDatabase: selectedDatabase,
      selectedReceiptArchive: archiveFile,
      receiptArchiveSha256: archiveBuild.archiveSha256,
      receiptArchiveLength: archiveBuild.archiveLength,
      stagingToken: stagingToken,
    );
    if (staged.length != 2) {
      throw StateError('Exactly two selected-generation artifacts are required.');
    }
    final stagedDatabase =
        staged.where((item) => item.kind == 'selected_database').single;
    final stagedReceiptArchive =
        staged.where((item) => item.kind == 'selected_receipt_archive').single;
    if (stagedReceiptArchive.sha256 != archiveBuild.archiveSha256 ||
        stagedReceiptArchive.length != archiveBuild.archiveLength) {
      throw StateError('Staged receipt archive differs from its build report.');
    }

    final integrity = await _finalIntegrityVerifier.verify(
      plan: plan,
      selectedSourceDatabase: selectedDatabase,
      selectedSourceReceipts: selectedReceiptDirectory,
      stagedDatabase: stagedDatabase,
      stagedReceiptArchive: stagedReceiptArchive,
      authenticatedReceiptArchiveSha256: archiveBuild.archiveSha256,
      authenticatedReceiptArchiveLength: archiveBuild.archiveLength,
      nativeStagingDirectoryPath: stagingRoot,
    );
    if (integrity.status != SelectedGenerationIntegrityStatus.verified) {
      throw StateError('Selected-generation final integrity verification failed.');
    }

    final binding = await _evidenceBinder.bind(
      plan: plan,
      readiness: readiness,
      integrity: integrity,
      journalSnapshots: journalSnapshots,
      stagedDatabase: stagedDatabase,
      stagedReceiptArchive: stagedReceiptArchive,
      nativeStagingDirectoryPath: stagingRoot,
    );
    final report = SelectedGenerationStagingOrchestrationReport._(
      profileId: plan.profileId.value,
      transactionFileName: plan.transactionFileName,
      explicitChoice: plan.choice,
      transactionPlanSha256: plan.transactionPlanSha256,
      archiveBuild: archiveBuild,
      stagedDatabase: stagedDatabase,
      stagedReceiptArchive: stagedReceiptArchive,
      finalIntegrity: integrity,
      evidenceBinding: binding,
    );
    if (!report.verified) {
      throw StateError('Selected-generation staging evidence did not reconcile.');
    }
    return report;
  }

  /// Extracts only after a separately authorized, six-snapshot preparation
  /// envelope has been created. The preparation must identify the exact staged
  /// archive and the next intent digest produced by [stageAndBind].
  Future<SelectedGenerationReceiptsDurabilityOrchestrationReport>
      extractAndVerifyDurability({
    required SelectedGenerationStagingOrchestrationReport staging,
    required SelectedReceiptsInstallationTransactionPreparation preparation,
    required String stagingToken,
  }) async {
    final binding = staging.evidenceBinding;
    if (!staging.verified ||
        !_safeToken(stagingToken) ||
        !preparation.preparationOnly ||
        preparation.profileId != staging.profileId ||
        preparation.transactionFileName != staging.transactionFileName ||
        preparation.transactionPlanSha256 != staging.transactionPlanSha256 ||
        preparation.stagedArchivePath !=
            p.normalize(p.absolute(staging.stagedReceiptArchive.path)) ||
        preparation.stagedArchiveLength != staging.stagedReceiptArchive.length ||
        preparation.stagedArchiveSha256 != staging.stagedReceiptArchive.sha256 ||
        preparation.expectedArchiveFormat !=
            RestoreCompensationSelectedReceiptsArchiveBuilder.archiveMagic ||
        preparation.expectedArchiveEntryCount !=
            staging.archiveBuild.receiptFileCount ||
        preparation.expectedArchiveTotalBytes !=
            staging.archiveBuild.receiptTotalBytes ||
        preparation.canonicalReceiptDirectoryPath !=
            binding.canonicalReceiptDirectoryPath ||
        preparation.stagingDirectoryPath != binding.stagingDirectoryPath ||
        preparation.journalIntentSha256 != binding.nextJournalIntentDigest) {
      throw StateError(
        'Receipt extraction preparation does not match the selected-generation staging binding and next journal intent.',
      );
    }

    final extraction = await _extractionStager.extractToPrivateStaging(
      preparation: preparation,
      stagingToken: stagingToken,
    );
    final durability = await _durabilityVerifier.verify(
      preparation: preparation,
      extraction: extraction,
      nativeProbe: _nativeProbe,
    );
    final report = SelectedGenerationReceiptsDurabilityOrchestrationReport._(
      profileId: staging.profileId,
      transactionFileName: staging.transactionFileName,
      transactionPlanSha256: staging.transactionPlanSha256,
      extraction: extraction,
      durability: durability,
    );
    if (!report.verified ||
        durability.sourceArchiveSha256 != staging.stagedReceiptArchive.sha256 ||
        durability.preparationDigest != preparation.preparationDigest) {
      throw StateError(
        'Selected receipt extraction and native durability evidence did not reconcile.',
      );
    }
    return report;
  }

  bool _safeToken(String value) =>
      RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(value);
}
