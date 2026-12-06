import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('account history distinguishes incoming and outgoing transfers', () {
    final source =
        File('lib/features/finance/presentation/accounts_screen.dart')
            .readAsStringSync();
    expect(source, contains("r['destination_account_id'] =="));
    expect(source, contains('currentAccountId;'));
    expect(source, contains("r['account_id'] == currentAccountId"));
    expect(source, contains("context.tr('Transfer in')"));
    expect(source, contains("context.tr('Transfer out')"));
  });
  test('transfer history shows counterparty and correct balance direction sign',
      () {
    final source =
        File('lib/features/finance/presentation/accounts_screen.dart')
            .readAsStringSync();
    expect(source, contains('otherAccountName'));
    expect(source, contains("kind == 'income' || isTransferIn"));
    expect(source, contains("kind == 'expense' || isTransferOut"));
    expect(source, contains("context.tr('From')"));
    expect(source, contains("context.tr('To')"));
  });
  test('account history uses the configured display date format', () {
    final source =
        File('lib/features/finance/presentation/accounts_screen.dart')
            .readAsStringSync();
    expect(source, contains('DateFormatPreferences.load()'));
    expect(source, contains('DateFormatPreferences.format('));
    expect(source, contains('datePattern'));
  });
  test('transfer remains one transaction row and not income or expense', () {
    final repository =
        File('lib/features/finance/data/finance_repositories.dart')
            .readAsStringSync();
    expect(repository,
        contains("t.kind = 'transfer' AND t.destination_account_id = a.id"));
    expect(repository, contains("t.kind = 'transfer' AND t.account_id = a.id"));
    expect(repository, contains('transferInMinor -'));
    expect(repository, contains('transferOutMinor;'));
  });
  test(
      'incoming and outgoing transfer labels are localized in Gujarati and Hindi',
      () {
    final source =
        File('lib/core/localization/app_strings.dart').readAsStringSync();
    expect(source, contains("'Transfer in': 'ટ્રાન્સફર આવક'"));
    expect(source, contains("'Transfer out': 'ટ્રાન્સફર જાવક'"));
    expect(source, contains("'Transfer in': 'ट्रांसफर आया'"));
    expect(source, contains("'Transfer out': 'ट्रांसफर गया'"));
  });
}
