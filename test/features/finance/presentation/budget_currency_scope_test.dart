import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('budget persistence and spend calculation use the selected currency',
      () {
    final repository = File(
      'lib/features/finance/data/finance_repositories.dart',
    ).readAsStringSync();

    expect(repository, contains("'currency_code': currencyCode"));
    expect(repository, contains("AND currency_code = ?"));
    expect(
        repository, contains("(budget['currency_code'] as String?) ?? 'INR'"));
  });

  test('budget creation and editing expose available account currencies', () {
    final screen = File(
      'lib/features/finance/presentation/budgets_screen.dart',
    ).readAsStringSync();

    expect(screen, contains("AccountRepository(pid, db).list()"));
    expect(screen, contains("account['currency_code']"));
    expect(screen, contains("labelText: context.tr('Currency')"));
    expect(screen, contains("currencyCode: currencyCode"));
  });

  test(
      'budget display uses its own currency instead of a hard-coded rupee sign',
      () {
    final screen = File(
      'lib/features/finance/presentation/budgets_screen.dart',
    ).readAsStringSync();
    final reports = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(screen, contains("final symbol = currency == 'INR'"));
    expect(reports, contains('final String currencyCode;'));
    expect(reports, contains("budget.currencyCode == 'INR'"));
    expect(reports, contains('budget.currencyCode,'));
  });

  test('schema v15 adds currency to existing budgets with INR compatibility',
      () {
    final schema = File(
      'lib/core/database/finance_schema.dart',
    ).readAsStringSync();

    expect(schema, contains('static const version = 19;'));
    expect(schema, contains('oldVersion < 15 && newVersion >= 15'));
    expect(
        schema,
        contains(
            'ALTER TABLE budgets ADD COLUMN currency_code TEXT NOT NULL DEFAULT'));
    expect(schema, contains("currency_code TEXT NOT NULL DEFAULT 'INR'"));
  });
}
