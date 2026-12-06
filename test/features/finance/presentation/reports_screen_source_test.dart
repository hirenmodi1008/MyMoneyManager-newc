import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'reports use selected local calendar range with UTC half-open boundaries',
      () {
    final screen = File('lib/features/finance/presentation/reports_screen.dart')
        .readAsStringSync();
    expect(screen, contains('final start = _customRangeStart ??'));
    expect(screen, contains('DateTime(_month.year, _month.month)'));
    expect(screen, contains('DateTime(_month.year, _month.month + 1)'));
    expect(screen, contains('final fromUtc = _utc(start)'));
    expect(screen, contains('final toUtc = _utc(end)'));
  });
  test('cash flow repository excludes deleted rows and transfers', () {
    final repository =
        File('lib/features/finance/data/finance_repositories.dart')
            .readAsStringSync();
    expect(
        repository,
        contains(
            'WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?'));
    expect(repository, contains("kind = 'income'"));
    expect(repository, contains("kind = 'expense'"));
  });
  test('category expenses are grouped separately by currency', () {
    final repository =
        File('lib/features/finance/data/finance_repositories.dart')
            .readAsStringSync();
    final screen = File('lib/features/finance/presentation/reports_screen.dart')
        .readAsStringSync();
    expect(repository,
        contains('GROUP BY t.currency_code, t.category_id, c.name'));
    expect(screen, contains('_expensesByCurrency[currency]'));
    expect(
        screen,
        contains(
            'Different currencies are reported separately without conversion.'));
  });
  test('reports route and dashboard shortcut are registered', () {
    final router = File('lib/app/router/app_router.dart').readAsStringSync();
    final dashboard =
        File('lib/features/dashboard/presentation/dashboard_screen.dart')
            .readAsStringSync();
    expect(router, contains("path: '/reports'"));
    expect(router, contains('ReportsScreen()'));
    expect(dashboard, contains("label: tr('Reports')"));
    expect(dashboard, contains("_open('/reports')"));
  });
}
