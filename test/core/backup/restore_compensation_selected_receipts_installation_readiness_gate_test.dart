import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_installation_readiness_gate.dart';

void main() {
  group('SelectedReceiptsInstallationReadinessReport', () {
    test('readiness evidence never grants mutation capabilities', () {
      final report = SelectedReceiptsInstallationReadinessReport(
        profileId: 'profile-1',
        transactionFileName: 'transaction.txn.jsonl',
        journalSnapshotCount: 6,
        journalIntentSha256: List<String>.filled(64, 'a').join(),
        authorizationSha256: List<String>.filled(64, 'b').join(),
        preparationSha256: List<String>.filled(64, 'c').join(),
        extractionSha256: List<String>.filled(64, 'd').join(),
        durabilityEvidenceSha256: List<String>.filled(64, 'e').join(),
        extractionDirectoryPath: '/private/staging/receipts',
        receiptFileCount: 2,
        receiptTotalBytes: 128,
        receiptManifestSha256: List<String>.filled(64, 'f').join(),
        readinessDigest: List<String>.filled(64, '0').join(),
      );

      expect(report.readyForSeparateInstallationAuthorization, isTrue);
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
