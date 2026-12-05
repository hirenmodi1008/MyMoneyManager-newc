import 'package:flutter_test/flutter_test.dart';

import 'package:my_money_manager/core/backup/restore_compensation_native_journal_preparation.dart';

void main() {
  test('journal preparation report requires one read-back snapshot', () {
    const valid = NativeJournalPreparationReport(
      transactionFileName: 'profile_txn.txn.jsonl',
      profileId: 'profile_1',
      markerPath: '/private/marker.json',
      markerDigest:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      snapshotCount: 1,
      durableNativeCapabilities: true,
    );
    expect(valid.verified, isTrue);
    const multiple = NativeJournalPreparationReport(
      transactionFileName: 'profile_txn.txn.jsonl',
      profileId: 'profile_1',
      markerPath: '/private/marker.json',
      markerDigest:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      snapshotCount: 2,
      durableNativeCapabilities: true,
    );
    expect(multiple.verified, isFalse);
  });
}
