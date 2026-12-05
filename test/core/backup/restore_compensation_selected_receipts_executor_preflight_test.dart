import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_executor_preflight.dart';

void main() {
  group('SelectedReceiptsExecutorPreflightReport', () {
    test('preflight evidence grants no mutation capabilities', () {
      final report = SelectedReceiptsExecutorPreflightReport(
        profileId: 'profile-1',
        transactionFileName: 'transaction.txn.jsonl',
        journalSnapshotCount: 6,
        journalIntentSha256: List<String>.filled(64, 'a').join(),
        approvalDigest: List<String>.filled(64, 'b').join(),
        preparationDigest: List<String>.filled(64, 'c').join(),
        extractionDirectoryPath: '/private/staging/receipts',
        canonicalReceiptDirectoryPath: '/private/profile/receipts',
        receiptFileCount: 1,
        receiptTotalBytes: 16,
        receiptManifestSha256: List<String>.filled(64, 'd').join(),
        preflightDigest: List<String>.filled(64, 'e').join(),
      );

      expect(report.preflightVerified, isTrue);
      expect(report.canInstallReceipts, isFalse);
      expect(report.canReplaceCanonicalReceiptDirectory, isFalse);
      expect(report.canInstallDatabase, isFalse);
      expect(report.canAppendJournal, isFalse);
      expect(report.canRollback, isFalse);
      expect(report.canUnlockProfile, isFalse);
      expect(report.canDeleteArtifacts, isFalse);
    });
  });
}
