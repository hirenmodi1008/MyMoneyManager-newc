import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_installation_transaction_designer.dart';

void main() {
  group('SelectedReceiptsInstallationTransactionDesign', () {
    test('design artifact never grants execution or mutation capabilities', () {
      final design = SelectedReceiptsInstallationTransactionDesign(
        profileId: 'profile-1',
        transactionFileName: 'transaction.txn.jsonl',
        transactionPlanSha256: List<String>.filled(64, 'a').join(),
        journalSnapshotCount: 6,
        journalIntentSha256: List<String>.filled(64, 'b').join(),
        approvalDigest: List<String>.filled(64, 'c').join(),
        preflightDigest: List<String>.filled(64, 'd').join(),
        extractionDirectoryPath: '/private/staging/receipts',
        canonicalReceiptDirectoryPath: '/private/profile/receipts',
        receiptFileCount: 1,
        receiptTotalBytes: 32,
        receiptManifestSha256: List<String>.filled(64, 'e').join(),
        steps: const [],
        recoveryRules: const [],
        requiredNativeCapabilities: const [],
        designDigest: List<String>.filled(64, 'f').join(),
      );

      expect(design.designOnly, isTrue);
      expect(design.requiresNativeDirectoryTransactionAdapter, isTrue);
      expect(design.currentNativeAdapterSupportsDirectoryPromotion, isFalse);
      expect(design.canExecute, isFalse);
      expect(design.canInstallReceipts, isFalse);
      expect(design.canReplaceCanonicalReceiptDirectory, isFalse);
      expect(design.canInstallDatabase, isFalse);
      expect(design.canAppendJournal, isFalse);
      expect(design.canRollback, isFalse);
      expect(design.canUnlockProfile, isFalse);
      expect(design.canDeleteArtifacts, isFalse);
    });
  });
}
