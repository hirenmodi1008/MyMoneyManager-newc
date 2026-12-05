import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_archive_extraction_stager.dart';

void main() {
  test('extraction report has no canonical installation capabilities', () {
    const report = SelectedReceiptsArchiveExtractionReport(
      profileId: 'profile_123',
      transactionFileName: 'profile_123.txn.jsonl',
      extractionDirectoryPath: '/private/staging/token_receipts_extracted',
      receiptFileCount: 2,
      receiptTotalBytes: 64,
      receiptManifestSha256:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      sourceArchiveSha256:
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      sourceArchiveLength: 128,
      extractionDigest:
          'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
      verified: true,
    );

    expect(report.verified, isTrue);
    expect(report.isPrivateStagingOnly, isTrue);
    expect(report.canInstallCanonicalReceipts, isFalse);
    expect(report.canReplaceCanonicalReceiptDirectory, isFalse);
    expect(report.canInstallDatabase, isFalse);
    expect(report.canAppendJournal, isFalse);
    expect(report.canRollback, isFalse);
    expect(report.canUnlockProfile, isFalse);
    expect(report.canDeleteArtifacts, isFalse);
  });
}
