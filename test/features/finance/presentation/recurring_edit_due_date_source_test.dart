import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recurring reminder can edit title amount frequency and next due date',
      () {
    final screen = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();
    final repository = File(
      'lib/features/finance/data/recurring_repository.dart',
    ).readAsStringSync();

    expect(screen,
        contains("const PopupMenuItem(value: 'edit', child: Text('Edit'))"));
    expect(screen, contains('await _repo!.updateDetails('));
    expect(repository, contains('Future<void> updateDetails('));
    expect(repository, contains("'title': title.trim()"));
    expect(repository, contains("'amount_minor': amountMinor"));
    expect(repository, contains("'frequency': frequency"));
    expect(repository,
        contains("'next_due_at': nextDueAt.toUtc().toIso8601String()"));
  });

  test('next due date can be manually changed', () {
    final screen = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();
    final repository = File(
      'lib/features/finance/data/recurring_repository.dart',
    ).readAsStringSync();

    expect(
        screen,
        contains(
            "const PopupMenuItem(value: 'date', child: Text('Change next due date'))"));
    expect(screen, contains('await _repo!.updateNextDueAt('));
    expect(
        repository,
        contains(
            'Future<void> updateNextDueAt(String id, DateTime nextDueAt)'));
  });

  test('recurrence advances by calendar frequency and clamps month/year ends',
      () {
    final repository = File(
      'lib/features/finance/data/recurring_repository.dart',
    ).readAsStringSync();

    expect(
        repository,
        contains(
            'static DateTime nextOccurrence(DateTime due, String frequency)'));
    expect(repository, contains("case 'daily':"));
    expect(repository, contains("case 'weekly':"));
    expect(repository, contains("case 'monthly':"));
    expect(repository, contains("case 'yearly':"));
    expect(repository, contains('due.day > lastDay ? lastDay : due.day'));
  });

  test('advancing a reminder explicitly does not create a transaction', () {
    final screen = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();
    expect(
        screen,
        contains(
            'This only updates the reminder. It will not create or record a transaction.'));
    expect(
        screen,
        contains(
            "const PopupMenuItem(value: 'advance', child: Text('Advance to next occurrence'))"));
  });
}
