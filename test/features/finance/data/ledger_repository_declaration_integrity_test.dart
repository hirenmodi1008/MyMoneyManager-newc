import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ledger repository declares overdue aging exactly once', () {
    final source = File(
      'lib/features/finance/data/ledger_repository.dart',
    ).readAsStringSync();

    final declarations = RegExp(
      r'Future<List<Map<String, Object\?>>>\s+overdueEntryAging\s*\(',
    ).allMatches(source);

    expect(declarations.length, 1);
  });

  test('overdue aging keeps the due-date and outstanding-only filters', () {
    final source = File(
      'lib/features/finance/data/ledger_repository.dart',
    ).readAsStringSync();

    expect(source, contains('e.due_date IS NOT NULL'));
    expect(source, contains('e.amount_minor > e.settled_minor'));
    expect(source, contains('daysOverdue <= 0'));
    expect(source, contains("'90+'")); 
  });
}
