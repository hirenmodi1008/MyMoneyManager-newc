import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('trend supports six and twelve selected calendar months', () {
    final screen = File('lib/features/finance/presentation/reports_screen.dart')
        .readAsStringSync();
    expect(screen, contains('int _trendMonths = 6;'));
    expect(screen, contains('SegmentedButton<int>'));
    expect(screen, contains("value: 6, label: Text(context.tr('6 months'))"));
    expect(screen, contains("value: 12, label: Text(context.tr('12 months'))"));
    expect(screen, contains('trendEnd.month - (_trendMonths - 1)'));
  });
  test('each trend month uses its own local calendar UTC half-open interval',
      () {
    final screen = File('lib/features/finance/presentation/reports_screen.dart')
        .readAsStringSync();
    final repository =
        File('lib/features/finance/data/finance_repositories.dart')
            .readAsStringSync();
    expect(screen, contains('transactionRepository.cashFlowTotalsByCurrency('));
    expect(screen, contains('fromUtc: _utc(month)'));
    expect(screen, contains('toUtc: _utc(monthEnd)'));
    expect(repository, contains("kind = 'income'"));
    expect(repository, contains("kind = 'expense'"));
  });
  test('trend data remains separated by currency', () {
    final screen = File('lib/features/finance/presentation/reports_screen.dart')
        .readAsStringSync();
    expect(screen, contains('final trendCurrencies = <String>{}'));
    expect(screen, contains('trendsMap[currency]'));
    expect(screen, contains('_TrendChartCard('));
  });
  test('chart labels income and expense with month labels', () {
    final screen = File('lib/features/finance/presentation/reports_screen.dart')
        .readAsStringSync();
    expect(screen, contains("label: 'Income'"));
    expect(screen, contains("label: 'Expense'"));
    expect(screen, contains("DateFormat('MMM').format(point.month)"));
    expect(screen, contains('SingleChildScrollView('));
    expect(screen, contains('scrollDirection: Axis.horizontal'));
  });
}
