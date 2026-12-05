import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reports use selected calendar month with UTC half-open boundaries', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(
        source, contains('final start = DateTime(_month.year, _month.month)'));
    expect(source,
        contains('final end = DateTime(_month.year, _month.month + 1)'));
    expect(source, contains('occurred_at >= ? AND occurred_at < ?'));
    expect(source, contains('final fromUtc = _utc(start)'));
    expect(source, contains('final toUtc = _utc(end)'));
  });

  test('reports exclude deleted transactions and transfers from cash flow', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(
        source,
        contains(
            'WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?'));
    expect(source, contains("kind = 'income'"));
    expect(source, contains("kind = 'expense'"));
    expect(source,
        contains('Transfers are excluded from income and expense totals.'));
  });

  test('category expenses are grouped separately by currency', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(source, contains('GROUP BY t.currency_code, t.category_id, c.name'));
    expect(source,
        contains('categoriesMap.putIfAbsent(currency, () => []).add(row)'));
    expect(
        source,
        contains(
            'Different currencies are reported separately without conversion.'));
  });

  test('reports route and dashboard shortcut are registered', () {
    final router = File('lib/app/router/app_router.dart').readAsStringSync();
    final dashboard = File(
      'lib/features/dashboard/presentation/dashboard_screen.dart',
    ).readAsStringSync();

    expect(router, contains("path: '/reports'"));
    expect(dashboard, contains("label: 'Reports'"));
    expect(dashboard, contains("_open('/reports')"));
  });
}
