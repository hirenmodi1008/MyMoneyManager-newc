import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'restore_compensation_selected_generation_installation_protocol.dart';
import 'restore_compensation_selected_receipts_executor_preflight.dart';

enum SelectedReceiptsExecutorDesignStep {
  revalidateApprovedPreflight,
  acquireExclusiveNativeTransactionLock,
  verifyCanonicalDestinationAndFilesystemIdentity,
  preserveCanonicalReceiptsDirectoryNoReplace,
  promoteExtractedReceiptsDirectoryNoReplace,
  syncAffectedParentDirectories,
  verifyCanonicalReceiptsManifest,
  completeReceiptsJournalOperation,
}

enum SelectedReceiptsExecutorRecoveryRule {
  originalDirectoryOnlyMayBePreserved,
  originalAndSelectedDirectoriesRequireManualReview,
  selectedDirectoryOnlyRequiresManualReview,
  neitherDirectoryRequiresManualReview,
  unsafeOrUnknownEntryRequiresManualReview,
  neverAutomaticallyRetryOrDelete,
}

/// A design-only plan for a future native receipts directory transaction.
///
/// It describes required operations and recovery boundaries. It is not an
/// executable command list and does not grant filesystem or journal mutation.
class SelectedReceiptsInstallationTransactionDesign {
  const SelectedReceiptsInstallationTransactionDesign({
    required this.profileId,
    required this.transactionFileName,
    required this.transactionPlanSha256,
    required this.journalSnapshotCount,
    required this.journalIntentSha256,
    required this.approvalDigest,
    required this.preflightDigest,
    required this.extractionDirectoryPath,
    required this.canonicalReceiptDirectoryPath,
    required this.receiptFileCount,
    required this.receiptTotalBytes,
    required this.receiptManifestSha256,
    required this.steps,
    required this.recoveryRules,
    required this.requiredNativeCapabilities,
    required this.designDigest,
  });

  final String profileId;
  final String transactionFileName;
  final String transactionPlanSha256;
  final int journalSnapshotCount;
  final String journalIntentSha256;
  final String approvalDigest;
  final String preflightDigest;
  final String extractionDirectoryPath;
  final String canonicalReceiptDirectoryPath;
  final int receiptFileCount;
  final int receiptTotalBytes;
  final String receiptManifestSha256;
  final List<SelectedReceiptsExecutorDesignStep> steps;
  final List<SelectedReceiptsExecutorRecoveryRule> recoveryRules;
  final List<String> requiredNativeCapabilities;
  final String designDigest;

  bool get designOnly => true;
  bool get requiresNativeDirectoryTransactionAdapter => true;
  bool get currentNativeAdapterSupportsDirectoryPromotion => false;
  bool get canExecute => false;
  bool get canInstallReceipts => false;
  bool get canReplaceCanonicalReceiptDirectory => false;
  bool get canInstallDatabase => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Converts a verified executor preflight into a deterministic design artifact.
/// No filesystem or journal APIs are invoked.
class RestoreCompensationSelectedReceiptsInstallationTransactionDesigner {
  final Sha256 _sha256 = Sha256();

  Future<SelectedReceiptsInstallationTransactionDesign> create({
    required SelectedReceiptsExecutorPreflightReport preflight,
    required SelectedGenerationInstallationTransactionPlan plan,
  }) async {
    final extracted =
        p.normalize(p.absolute(preflight.extractionDirectoryPath));
    final canonical = p.normalize(
      p.absolute(preflight.canonicalReceiptDirectoryPath),
    );

    if (!preflight.preflightVerified ||
        preflight.canInstallReceipts ||
        preflight.canReplaceCanonicalReceiptDirectory ||
        preflight.canInstallDatabase ||
        preflight.canAppendJournal ||
        preflight.canRollback ||
        preflight.canUnlockProfile ||
        preflight.canDeleteArtifacts ||
        preflight.profileId != plan.profileId.value ||
        preflight.transactionFileName != plan.transactionFileName ||
        preflight.journalSnapshotCount != 6 ||
        plan.journalSnapshotCount != 5 ||
        preflight.receiptFileCount < 0 ||
        preflight.receiptTotalBytes < 0 ||
        !_isSha256(preflight.journalIntentSha256) ||
        !_isSha256(preflight.approvalDigest) ||
        !_isSha256(preflight.preparationDigest) ||
        !_isSha256(preflight.receiptManifestSha256) ||
        !_isSha256(preflight.preflightDigest) ||
        extracted == canonical ||
        p.isWithin(extracted, canonical) ||
        p.isWithin(canonical, extracted)) {
      throw StateError(
          'A valid isolated receipts executor preflight is required for transaction design.');
    }

    final preflightCanonical = [
      preflight.profileId,
      plan.transactionFileName,
      '6',
      preflight.journalIntentSha256,
      preflight.approvalDigest,
      preflight.preparationDigest,
      extracted,
      canonical,
      preflight.receiptFileCount.toString(),
      preflight.receiptTotalBytes.toString(),
      preflight.receiptManifestSha256,
    ].join('\n');
    if (await _digest(preflightCanonical) != preflight.preflightDigest) {
      throw StateError('Receipts executor preflight digest is invalid.');
    }

    const steps = [
      SelectedReceiptsExecutorDesignStep.revalidateApprovedPreflight,
      SelectedReceiptsExecutorDesignStep.acquireExclusiveNativeTransactionLock,
      SelectedReceiptsExecutorDesignStep
          .verifyCanonicalDestinationAndFilesystemIdentity,
      SelectedReceiptsExecutorDesignStep
          .preserveCanonicalReceiptsDirectoryNoReplace,
      SelectedReceiptsExecutorDesignStep
          .promoteExtractedReceiptsDirectoryNoReplace,
      SelectedReceiptsExecutorDesignStep.syncAffectedParentDirectories,
      SelectedReceiptsExecutorDesignStep.verifyCanonicalReceiptsManifest,
      SelectedReceiptsExecutorDesignStep.completeReceiptsJournalOperation,
    ];
    const recoveryRules = [
      SelectedReceiptsExecutorRecoveryRule.originalDirectoryOnlyMayBePreserved,
      SelectedReceiptsExecutorRecoveryRule
          .originalAndSelectedDirectoriesRequireManualReview,
      SelectedReceiptsExecutorRecoveryRule
          .selectedDirectoryOnlyRequiresManualReview,
      SelectedReceiptsExecutorRecoveryRule.neitherDirectoryRequiresManualReview,
      SelectedReceiptsExecutorRecoveryRule
          .unsafeOrUnknownEntryRequiresManualReview,
      SelectedReceiptsExecutorRecoveryRule.neverAutomaticallyRetryOrDelete,
    ];
    const nativeRequirements = [
      'descriptor-relative no-follow directory inspection',
      'exclusive transaction lock held across the full operation',
      'same-filesystem validation for both directory renames',
      'atomic no-replace directory rename for canonical preservation',
      'atomic no-replace directory rename for selected receipts promotion',
      'durable fsync of every affected parent directory',
      'read-only inspection of source and destination after interruption',
    ];

    final canonicalDesign = [
      preflight.profileId,
      plan.transactionFileName,
      plan.transactionPlanSha256,
      '6',
      preflight.journalIntentSha256,
      preflight.approvalDigest,
      preflight.preflightDigest,
      extracted,
      canonical,
      preflight.receiptFileCount.toString(),
      preflight.receiptTotalBytes.toString(),
      preflight.receiptManifestSha256,
      steps.map((step) => step.name).join(','),
      recoveryRules.map((rule) => rule.name).join(','),
      nativeRequirements.join('\n'),
    ].join('\n');

    return SelectedReceiptsInstallationTransactionDesign(
      profileId: preflight.profileId,
      transactionFileName: plan.transactionFileName,
      transactionPlanSha256: plan.transactionPlanSha256,
      journalSnapshotCount: 6,
      journalIntentSha256: preflight.journalIntentSha256,
      approvalDigest: preflight.approvalDigest,
      preflightDigest: preflight.preflightDigest,
      extractionDirectoryPath: extracted,
      canonicalReceiptDirectoryPath: canonical,
      receiptFileCount: preflight.receiptFileCount,
      receiptTotalBytes: preflight.receiptTotalBytes,
      receiptManifestSha256: preflight.receiptManifestSha256,
      steps: List.unmodifiable(steps),
      recoveryRules: List.unmodifiable(recoveryRules),
      requiredNativeCapabilities: List.unmodifiable(nativeRequirements),
      designDigest: await _digest(canonicalDesign),
    );
  }

  Future<String> _digest(String value) async =>
      _hex((await _sha256.hash(value.codeUnits)).bytes);

  String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
}
