import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_selected_generation_evidence_binding.dart';
import 'restore_compensation_selected_generation_final_integrity_verifier.dart';
import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_generation_journal_append_preparation.dart';
import 'restore_compensation_selected_generation_journal_commit_gate.dart';
import 'restore_compensation_selected_receipts_installation_authorization_gate.dart';
import 'restore_compensation_selected_receipts_installation_preflight.dart';

/// Immutable, preparation-only envelope for a future receipts installation.
///
/// This object identifies the authenticated staged archive and intended
/// canonical receipt directory. It is not an instruction to extract or
/// replace files, and it carries no filesystem mutation capability.
class SelectedReceiptsInstallationTransactionPreparation {
  const SelectedReceiptsInstallationTransactionPreparation({
    required this.profileId,
    required this.transactionFileName,
    required this.transactionPlanSha256,
    required this.authorizationSha256,
    required this.preflightEvidenceSha256,
    required this.journalIntentSha256,
    required this.stagedArchivePath,
    required this.stagedArchiveLength,
    required this.stagedArchiveSha256,
    required this.expectedArchiveFormat,
    required this.expectedArchiveEntryCount,
    required this.expectedArchiveTotalBytes,
    required this.canonicalReceiptDirectoryPath,
    required this.stagingDirectoryPath,
    required this.preparationDigest,
  });

  final String profileId;
  final String transactionFileName;
  final String transactionPlanSha256;
  final String authorizationSha256;
  final String preflightEvidenceSha256;
  final String journalIntentSha256;
  final String stagedArchivePath;
  final int stagedArchiveLength;
  final String stagedArchiveSha256;
  final String expectedArchiveFormat;
  final int expectedArchiveEntryCount;
  final int expectedArchiveTotalBytes;
  final String canonicalReceiptDirectoryPath;
  final String stagingDirectoryPath;
  final String preparationDigest;

  bool get preparationOnly => true;
  bool get canExtractReceipts => false;
  bool get canCreateDestination => false;
  bool get canReplaceCanonicalReceiptDirectory => false;
  bool get canInstallDatabase => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Re-runs Milestone 30 preflight and creates a deterministic description of
/// the future receipts operation. No journal append or filesystem write is
/// performed by this protocol.
class RestoreCompensationSelectedReceiptsInstallationTransactionPreparer {
  RestoreCompensationSelectedReceiptsInstallationTransactionPreparer({
    RestoreCompensationSelectedReceiptsInstallationPreflight? preflight,
  }) : _preflight = preflight ??
            RestoreCompensationSelectedReceiptsInstallationPreflight();

  final RestoreCompensationSelectedReceiptsInstallationPreflight _preflight;
  final Sha256 _sha256 = Sha256();

  Future<SelectedReceiptsInstallationTransactionPreparation> prepare({
    required SelectedReceiptsInstallationExecutionAuthorization authorization,
    required SelectedGenerationJournalCommitAuthorization journalAuthorization,
    required SelectedGenerationJournalAppendPreparation appendPreparation,
    required SelectedGenerationInstallationTransactionPlan plan,
    required SelectedGenerationInstallationEvidenceBinding binding,
    required SelectedGenerationFinalIntegrityReport integrity,
    required NativeDurableCompensationTransactionJournalStore journalStore,
  }) async {
    final report = await _preflight.verify(
      authorization: authorization,
      journalAuthorization: journalAuthorization,
      preparation: appendPreparation,
      plan: plan,
      binding: binding,
      integrity: integrity,
      journalStore: journalStore,
    );
    if (!report.preflightVerified ||
        report.journalSnapshotCount != 6 ||
        report.profileId != plan.profileId.value ||
        report.transactionFileName != plan.transactionFileName ||
        report.journalIntentSha256 != authorization.journalIntentSha256 ||
        report.stagedReceiptArchiveSha256 !=
            authorization.stagedReceiptArchiveSha256 ||
        report.stagedReceiptArchiveLength !=
            authorization.stagedReceiptArchiveLength ||
        report.stagedDatabaseSha256 != authorization.stagedDatabaseSha256 ||
        report.stagedDatabaseLength != authorization.stagedDatabaseLength ||
        !report.stagingDirectoryVerified ||
        !report.receiptArchiveStructureVerified) {
      throw StateError(
          'A verified receipts preflight report is required for transaction preparation.');
    }

    final stageRoot =
        p.normalize(p.absolute(integrity.nativeStagingDirectoryPath));
    final archivePath =
        p.normalize(p.absolute(reportArchivePath(authorization)));
    final canonicalReceipts =
        p.normalize(p.absolute(integrity.canonicalReceiptDirectoryPath));
    if (p.dirname(archivePath) != stageRoot ||
        _overlaps(stageRoot, canonicalReceipts) ||
        _overlaps(archivePath, canonicalReceipts)) {
      throw StateError(
          'Receipt archive and canonical receipt destination are not isolated.');
    }

    final preflightCanonical = [
      report.status.name,
      report.profileId,
      report.transactionFileName,
      report.journalSnapshotCount.toString(),
      report.journalIntentSha256,
      report.stagedReceiptArchiveSha256,
      report.stagedReceiptArchiveLength.toString(),
      report.archiveEntryCount.toString(),
      report.archiveTotalBytes.toString(),
      report.stagedDatabaseSha256,
      report.stagedDatabaseLength.toString(),
      report.stagingDirectoryVerified.toString(),
      report.receiptArchiveStructureVerified.toString(),
      report.detailCode,
    ].join('\n');
    final preflightDigest = await _digest(preflightCanonical);

    final canonical = [
      plan.profileId.value,
      plan.transactionFileName,
      plan.transactionPlanSha256,
      authorization.authorizationDigest,
      preflightDigest,
      authorization.journalIntentSha256,
      archivePath,
      report.stagedReceiptArchiveLength.toString(),
      report.stagedReceiptArchiveSha256,
      'MMMRCPT1',
      report.archiveEntryCount.toString(),
      report.archiveTotalBytes.toString(),
      canonicalReceipts,
      stageRoot,
    ].join('\n');
    final preparationDigest = await _digest(canonical);

    return SelectedReceiptsInstallationTransactionPreparation(
      profileId: plan.profileId.value,
      transactionFileName: plan.transactionFileName,
      transactionPlanSha256: plan.transactionPlanSha256,
      authorizationSha256: authorization.authorizationDigest,
      preflightEvidenceSha256: preflightDigest,
      journalIntentSha256: authorization.journalIntentSha256,
      stagedArchivePath: archivePath,
      stagedArchiveLength: report.stagedReceiptArchiveLength,
      stagedArchiveSha256: report.stagedReceiptArchiveSha256,
      expectedArchiveFormat: 'MMMRCPT1',
      expectedArchiveEntryCount: report.archiveEntryCount,
      expectedArchiveTotalBytes: report.archiveTotalBytes,
      canonicalReceiptDirectoryPath: canonicalReceipts,
      stagingDirectoryPath: stageRoot,
      preparationDigest: preparationDigest,
    );
  }

  String reportArchivePath(
    SelectedReceiptsInstallationExecutionAuthorization authorization,
  ) =>
      authorization.stagedReceiptArchivePath;

  Future<String> _digest(String value) async {
    final result = await _sha256.hash(value.codeUnits);
    return result.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  bool _overlaps(String first, String second) {
    final a = p.normalize(p.absolute(first));
    final b = p.normalize(p.absolute(second));
    return a == b || p.isWithin(a, b) || p.isWithin(b, a);
  }
}
