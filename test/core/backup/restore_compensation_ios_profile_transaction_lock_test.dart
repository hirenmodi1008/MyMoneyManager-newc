import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_ios_profile_transaction_lock.dart';

void main() {
  const validProfile = '123e4567-e89b-42d3-a456-426614174000';

  test('accepts canonical UUIDv4 and generated transaction identifier', () {
    expect(
      RestoreCompensationIosProfileTransactionLock.hasValidIdentifiers(
        profileId: validProfile,
        transactionId: 'restore_txn_123',
      ),
      isTrue,
    );
  });

  test('rejects malformed profile and path-like transaction identifiers', () {
    for (final profile in [
      '',
      '../profile',
      '123e4567-e89b-12d3-a456-426614174000'
    ]) {
      expect(
        RestoreCompensationIosProfileTransactionLock.hasValidIdentifiers(
          profileId: profile,
          transactionId: 'restore_txn_123',
        ),
        isFalse,
      );
    }
    for (final transaction in ['', '../txn', 'txn/name', r'txn\name']) {
      expect(
        RestoreCompensationIosProfileTransactionLock.hasValidIdentifiers(
          profileId: validProfile,
          transactionId: transaction,
        ),
        isFalse,
      );
    }
  });
}
