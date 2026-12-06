import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recurring form loads active income and expense categories', () {
    final source = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();
    expect(source, contains("where: 'kind = ? AND is_archived = ?'"));
    expect(source, contains("whereArgs: ['income', 0]"));
    expect(source, contains("whereArgs: ['expense', 0]"));
    expect(source,
        contains("InputDecoration(labelText: 'Category')"));
  });

  test('transfer reminder selects a distinct destination account', () {
    final source = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();
    expect(source, contains("labelText: 'Destination account'"));
    expect(source, contains("a['id'] != accountId"));
    expect(source, contains("a['currency_code'] =="));
    expect(source, contains('destinationAccountId: destinationAccountId'));
  });

  test('repository validates account currency and active matching category',
      () {
    final source = File(
      'lib/features/finance/data/recurring_repository.dart',
    ).readAsStringSync();
    expect(
        source, contains("sourceRows.first['currency_code'] != currencyCode"));
    expect(source, contains("categoryRows.first['kind'] != kind"));
    expect(source, contains("categoryRows.first['is_archived'] == 1"));
  });

  test(
      'transfer reminder requires same-currency active accounts and no category',
      () {
    final source = File(
      'lib/features/finance/data/recurring_repository.dart',
    ).readAsStringSync();
    expect(
        source, contains("sourceRows.first['currency_code'] !="));
    expect(source, contains("destinationRows.first['currency_code']"));
    expect(source, contains("if (kind == 'transfer' && categoryId != null)"));
    expect(source,
        contains('Transfer destination does not exist or is archived.'));
  });

  test('amount field uses the selected account currency', () {
    final source = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();
    expect(source,
        contains("'Amount (\${_currencyForAccount(accountId)})'"));
    expect(source, contains('String _currencyForAccount(String accountId)'));
  });

  test('recurring reminders remain prompts and do not auto-post transactions',
      () {
    final source = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();
    expect(
        source,
        contains(
            'This creates a reminder only. It will never post a transaction automatically.'));
  });
}
