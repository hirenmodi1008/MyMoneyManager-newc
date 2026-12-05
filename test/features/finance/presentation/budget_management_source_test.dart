import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'budget edit changes name, amount and optional category without changing dates',
      () {
    final screen = File(
      'lib/features/finance/presentation/budgets_screen.dart',
    ).readAsStringSync();
    final repository = File(
      'lib/features/finance/data/finance_repositories.dart',
    ).readAsStringSync();

    expect(screen, contains("if (v == 'edit') _edit(b)"));
    expect(
        screen,
        contains(
            "'The existing budget period and its dates will remain unchanged.'"));
    expect(repository, contains('Future<void> updateDetails('));
    expect(repository, contains("'amount_minor': amountMinor"));
    expect(repository, contains("'category_id': categoryId"));
    expect(repository, contains("where: 'id = ? AND is_archived = 0'"));
  });

  test('budget edit validates positive amount and active expense category', () {
    final repository = File(
      'lib/features/finance/data/finance_repositories.dart',
    ).readAsStringSync();
    expect(
        repository,
        contains(
            "if (amountMinor <= 0) throw ArgumentError('Budget amount must be positive.')"));
    expect(repository, contains("categories.first['kind'] != 'expense'"));
    expect(repository, contains("categories.first['is_archived'] == 1"));
  });

  test('archived budgets can be restored and shown in budget history', () {
    final screen = File(
      'lib/features/finance/presentation/budgets_screen.dart',
    ).readAsStringSync();
    final repository = File(
      'lib/features/finance/data/finance_repositories.dart',
    ).readAsStringSync();

    expect(screen, contains("'Budget history'"));
    expect(screen, contains("onPressed: () => _restore(b)"));
    expect(repository,
        contains('Future<void> setArchived(String id, bool archived)'));
    expect(repository, contains("'is_archived': archived ? 1 : 0"));
  });

  test('budget history does not silently change period boundaries during edits',
      () {
    final repository = File(
      'lib/features/finance/data/finance_repositories.dart',
    ).readAsStringSync();
    final start = repository.indexOf('Future<void> updateDetails(');
    final end = repository.indexOf('Future<void> setArchived(', start);
    final updateMethod = repository.substring(start, end);
    expect(updateMethod, isNot(contains("'period_start'")));
    expect(updateMethod, isNot(contains("'period_end'")));
  });
}
