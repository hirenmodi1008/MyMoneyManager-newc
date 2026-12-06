import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('new reminders collect both a local date and local time', () {
    final source = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();

    expect(source, contains('First reminder date and time'));
    expect(source, contains('showDatePicker('));
    expect(source, contains('showTimePicker('));
    expect(
        source,
        contains(
            'return DateTime(date.year, date.month, date.day, time.hour, time.minute);'));
  });

  test('editing a reminder allows changing both due date and time', () {
    final source = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();

    expect(source, contains('Next due date and time'));
    expect(source, contains('await _pickLocalDateTime('));
    expect(source, contains('nextDueAt: due'));
  });

  test('change next due action updates the selected date and time', () {
    final source = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();

    expect(
        source,
        contains(
            'await _repo!.updateNextDueAt(rule[\'id\'] as String, picked)'));
    expect(source, contains('pickerContext: context'));
  });

  test('reminder cards and advance confirmation display local time', () {
    final source = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();

    expect(source, contains('String _formatDueDateTime(DateTime value)'));
    expect(source, contains('formatTimeOfDay('));
    expect(source, contains('_formatDueDateTime(due)'));
    expect(source, contains('_formatDueDateTime(next)'));
  });

  test('due timestamps continue to be stored as UTC in repository', () {
    final source = File(
      'lib/features/finance/data/recurring_repository.dart',
    ).readAsStringSync();

    expect(
        source, contains("'next_due_at': nextDueAt.toUtc().toIso8601String()"));
  });
}
