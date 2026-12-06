import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_native_durability_verifier.dart';

void main() {
  test('native durability report does not authorize installation or cleanup',
      () {
    const report = SelectedReceiptsNativeDurabilityReport(
      profileId: 'profile_123',
      transactionFileName: 'profile_123.txn.jsonl',
      extractionDirectoryPath: '/private/staging/token_receipts_extracted',
      receiptFileCount: 2,
      receiptDirectoryCount: 3,
      receiptTotalBytes: 64,
      receiptManifestSha256:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      nativeFilesSynced: true,
      nativeDirectoriesSynced: true,
      stagingParentSynced: true,
      sourceArchiveSha256:
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      preparationDigest:
          'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
      durabilityEvidenceDigest:
          'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
    );

    expect(report.fullyDurable, isTrue);
    expect(report.canInstallCanonicalReceipts, isFalse);
    expect(report.canReplaceCanonicalReceiptDirectory, isFalse);
    expect(report.canInstallDatabase, isFalse);
    expect(report.canAppendJournal, isFalse);
    expect(report.canRollback, isFalse);
    expect(report.canUnlockProfile, isFalse);
    expect(report.canDeleteArtifacts, isFalse);
  });
}
