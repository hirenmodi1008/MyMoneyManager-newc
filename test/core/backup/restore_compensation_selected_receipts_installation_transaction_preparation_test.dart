import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_installation_transaction_preparation.dart';

void main() {
  test('transaction preparation exposes no filesystem or journal capabilities',
      () {
    const preparation = SelectedReceiptsInstallationTransactionPreparation(
      profileId: 'profile_123',
      transactionFileName: 'profile_123.txn.jsonl',
      transactionPlanSha256:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      authorizationSha256:
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      preflightEvidenceSha256:
          'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
      journalIntentSha256:
          'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
      stagedArchivePath: '/private/staging/receipts.stage',
      stagedArchiveLength: 128,
      stagedArchiveSha256:
          'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee',
      expectedArchiveFormat: 'MMMRCPT1',
      expectedArchiveEntryCount: 1,
      expectedArchiveTotalBytes: 12,
      canonicalReceiptDirectoryPath: '/profiles/profile_123/receipts',
      stagingDirectoryPath: '/private/staging',
      preparationDigest:
          'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',
    );

    expect(preparation.preparationOnly, isTrue);
    expect(preparation.canExtractReceipts, isFalse);
    expect(preparation.canCreateDestination, isFalse);
    expect(preparation.canReplaceCanonicalReceiptDirectory, isFalse);
    expect(preparation.canInstallDatabase, isFalse);
    expect(preparation.canAppendJournal, isFalse);
    expect(preparation.canRollback, isFalse);
    expect(preparation.canUnlockProfile, isFalse);
    expect(preparation.canDeleteArtifacts, isFalse);
  });
}
