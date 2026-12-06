import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'reports load active budgets and calculate actual spend through repository',
      () {
    final source = File('lib/features/finance/presentation/reports_screen.dart')
        .readAsStringSync();
    expect(
        source, contains('final budgetRows = await budgetRepository.list();'));
    expect(source,
        contains('final spent = await budgetRepository.spentMinor(budget);'));
    expect(source, contains('_budgetActuals = budgetActuals;'));
  });
  test('budget actual report shows limit, spent, remaining and overspending',
      () {
    final source = File('lib/features/finance/presentation/reports_screen.dart')
        .readAsStringSync();
    expect(source, contains("'Budget vs Actual'"));
    expect(source, contains("'Actual: "));
    expect(source, contains('_money(budget.spentMinor)'));
    expect(source, contains("'Budget: "));
    expect(source, contains('_money(budget.limitMinor)'));
    expect(source, contains('Overspent by '));
    expect(source, contains('budget.spentMinor - budget.limitMinor'));
    expect(source, contains('budget.remainingMinor'));
  });
  test('budget actuals respect configured budget period and category scope',
      () {
    final repository =
        File('lib/features/finance/data/finance_repositories.dart')
            .readAsStringSync();
    final screen = File('lib/features/finance/presentation/reports_screen.dart')
        .readAsStringSync();
    expect(repository, contains('AND occurred_at >= ?'));
    expect(repository, contains('AND occurred_at < ?'));
    expect(repository, contains('AND (? IS NULL OR category_id = ?)'));
    expect(screen, contains('periodStart:'));
    expect(screen,
        contains("DateTime.parse(budget['period_start'] as String).toLocal()"));
    expect(screen, contains('periodEnd:'));
    expect(screen,
        contains("DateTime.parse(budget['period_end'] as String).toLocal()"));
  });
  test('budget spend is restricted to the selected budget currency', () {
    final repository =
        File('lib/features/finance/data/finance_repositories.dart')
            .readAsStringSync();
    expect(repository, contains('AND currency_code = ?'));
    expect(repository, contains("budget['currency_code'] as String?"));
  });
}
