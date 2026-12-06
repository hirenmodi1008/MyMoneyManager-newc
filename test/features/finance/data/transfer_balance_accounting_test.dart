import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/features/finance/data/finance_repositories.dart';

void main() {
  group('AccountBalance transfer accounting', () {
    test('counts transfers as balance movement, not income or expense', () {
      const balance = AccountBalance(
        accountId: 'bank_main',
        currencyCode: 'INR',
        openingBalanceMinor: 100000,
        incomeMinor: 25000,
        expenseMinor: 12000,
        transferInMinor: 8000,
        transferOutMinor: 5000,
      );

      expect(balance.currentBalanceMinor, 116000);
      expect(balance.incomeMinor, 25000);
      expect(balance.expenseMinor, 12000);
      expect(balance.transferInMinor, 8000);
      expect(balance.transferOutMinor, 5000);
    });

    test(
        'outgoing and incoming sides of a transfer net to zero across accounts',
        () {
      const source = AccountBalance(
        accountId: 'cash',
        currencyCode: 'INR',
        openingBalanceMinor: 50000,
        incomeMinor: 0,
        expenseMinor: 0,
        transferInMinor: 0,
        transferOutMinor: 15000,
      );
      const destination = AccountBalance(
        accountId: 'bank',
        currencyCode: 'INR',
        openingBalanceMinor: 20000,
        incomeMinor: 0,
        expenseMinor: 0,
        transferInMinor: 15000,
        transferOutMinor: 0,
      );

      expect(
          source.currentBalanceMinor + destination.currentBalanceMinor, 70000);
    });
  });

  group('MoneyTransactionRecord transfer persistence', () {
    test('represents one transfer as one row with source and destination', () {
      const transfer = MoneyTransactionRecord(
        id: 'transfer_1',
        kind: 'transfer',
        amountMinor: 15000,
        occurredAt: '2026-12-03T10:00:00.000Z',
        accountId: 'cash',
        destinationAccountId: 'bank',
      );

      final row = transfer.toMap(DateTime.utc(2026, 12, 3, 10, 1));

      expect(row['kind'], 'transfer');
      expect(row['amount_minor'], 15000);
      expect(row['account_id'], 'cash');
      expect(row['destination_account_id'], 'bank');
      expect(row['category_id'], isNull);
      expect(row.keys.where((key) => key == 'id'), hasLength(1));
    });

    test('serializes creation and update timestamps in UTC', () {
      const transaction = MoneyTransactionRecord(
        id: 'expense_1',
        kind: 'expense',
        amountMinor: 1250,
        occurredAt: '2026-12-03T10:00:00.000Z',
        accountId: 'bank',
      );

      final row = transaction.toMap(DateTime.utc(2026, 12, 3, 10, 1));

      expect(row['created_at'], '2026-12-03T10:01:00.000Z');
      expect(row['updated_at'], '2026-12-03T10:01:00.000Z');
    });
  });
}
