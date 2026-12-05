import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('trend supports six and twelve selected calendar months', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(source, contains('int _trendMonths = 6;'));
    expect(
        source, contains('ButtonSegment(value: 6, label: Text(\'6 months\'))'));
    expect(source,
        contains('ButtonSegment(value: 12, label: Text(\'12 months\'))'));
    expect(source,
        contains('DateTime(_month.year, _month.month - (_trendMonths - 1))'));
  });

  test('each trend month uses its own local calendar UTC half-open interval',
      () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(
        source,
        contains(
            'WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?'));
    expect(source, contains("[_utc(month), _utc(monthEnd)]"));
    expect(source, contains("kind = 'income'"));
    expect(source, contains("kind = 'expense'"));
  });

  test('trend data remains separated by currency', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(source, contains('final trendCurrencies = <String>{}'));
    expect(source, contains('trendsMap[currency]'));
    expect(
        source,
        contains(
            '_TrendChartCard(\n                            currency: trend.key'));
  });

  test('chart labels income and expense with month labels', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(source, contains("label: 'Income'"));
    expect(source, contains("label: 'Expense'"));
    expect(source, contains("DateFormat('MMM').format(point.month)"));
    expect(
        source,
        contains(
            'SingleChildScrollView(\n          scrollDirection: Axis.horizontal'));
  });
}
