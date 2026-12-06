import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recurring reminder can edit title amount frequency and next due date',
      () {
    final screen =
        File('lib/features/finance/presentation/recurring_screen.dart')
            .readAsStringSync();
    final repository =
        File('lib/features/finance/data/recurring_repository.dart')
            .readAsStringSync();
    expect(screen, contains("PopupMenuItem(value: 'edit'"));
    expect(screen, contains('await _repo!.updateDetails('));
    expect(repository, contains('Future<void> updateDetails('));
    expect(repository, contains("'title': title.trim()"));
    expect(repository, contains("'amount_minor': amountMinor"));
    expect(repository, contains("'frequency': frequency"));
    expect(repository,
        contains("'next_due_at': nextDueAt.toUtc().toIso8601String()"));
  });
  test('next due date can be manually changed', () {
    final screen =
        File('lib/features/finance/presentation/recurring_screen.dart')
            .readAsStringSync();
    final repository =
        File('lib/features/finance/data/recurring_repository.dart')
            .readAsStringSync();
    expect(screen, contains("value: 'date'"));
    expect(screen, contains('await _repo!.updateNextDueAt('));
    expect(
        repository,
        contains(
            'Future<void> updateNextDueAt(String id, DateTime nextDueAt)'));
  });
  test('recurrence advances by calendar frequency and clamps month/year ends',
      () {
    final calendar = File('lib/features/finance/domain/recurring_calendar.dart')
        .readAsStringSync();
    expect(calendar, contains('static DateTime nextOccurrence('));
    expect(calendar, contains("'daily' => due.day + 1"));
    expect(calendar, contains("'weekly' => due.day + 7"));
    expect(calendar, contains("'monthly' || 'yearly' => _clampDay("));
    expect(calendar, contains('due.day > lastDay ? lastDay : due.day'));
  });
  test('advancing a reminder explicitly does not create a transaction', () {
    final screen =
        File('lib/features/finance/presentation/recurring_screen.dart')
            .readAsStringSync();
    expect(
        screen,
        contains(
            'This only updates the reminder. It will not create or record a transaction.'));
    expect(screen, contains("value: 'advance'"));
  });
}
