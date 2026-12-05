import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_installation_preflight.dart';

void main() {
  test('preflight report never authorizes installation or cleanup', () {
    const report = SelectedReceiptsInstallationPreflightReport(
      status: SelectedReceiptsInstallationPreflightStatus.verified,
      profileId: 'profile_123',
      transactionFileName: 'profile_123.txn.jsonl',
      journalSnapshotCount: 6,
      journalIntentSha256:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      stagedReceiptArchiveSha256:
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      stagedReceiptArchiveLength: 128,
      archiveEntryCount: 1,
      archiveTotalBytes: 12,
      stagedDatabaseSha256:
          'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
      stagedDatabaseLength: 256,
      stagingDirectoryVerified: true,
      receiptArchiveStructureVerified: true,
      detailCode: 'RECEIPTS_PREFLIGHT_VERIFIED_READ_ONLY',
    );

    expect(report.preflightVerified, isTrue);
    expect(report.canInstallReceipts, isFalse);
    expect(report.canInstallDatabase, isFalse);
    expect(report.canReplaceCanonicalFiles, isFalse);
    expect(report.canRollback, isFalse);
    expect(report.canUnlockProfile, isFalse);
    expect(report.canDeleteArtifacts, isFalse);
  });
}
