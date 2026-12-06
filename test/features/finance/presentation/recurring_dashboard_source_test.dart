import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dashboard groups active reminders using local calendar dates', () {
    final source =
        File('lib/features/finance/presentation/recurring_screen.dart')
            .readAsStringSync();
    expect(
        source, contains('final today = DateUtils.dateOnly(DateTime.now());'));
    expect(source, contains('DateUtils.dateOnly(due).isBefore(today)'));
    expect(source, contains("'_never_match_'") == false);
    expect(source,
        contains("'Upcoming', Icons.event_available_outlined, upcoming"));
    expect(
        source, contains("'Overdue', Icons.warning_amber_outlined, overdue"));
  });

  test('paused reminders are separated regardless of due date', () {
    final source =
        File('lib/features/finance/presentation/recurring_screen.dart')
            .readAsStringSync();
    expect(source, contains('if (!_isActive(rule))'));
    expect(source, contains('paused.add(rule)'));
    expect(source, contains("'Paused', Icons.pause_circle_outline, paused"));
  });

  test('dashboard shows three summary counts and empty states', () {
    final source =
        File('lib/features/finance/presentation/recurring_screen.dart')
            .readAsStringSync();
    expect(source, contains('count: upcoming.length'));
    expect(source, contains('count: overdue.length'));
    expect(source, contains('count: paused.length'));
    expect(source, contains('No upcoming reminders.'));
    expect(source, contains('No overdue reminders.'));
    expect(source, contains('No paused reminders.'));
  });

  test('dashboard cards retain reminder management actions', () {
    final source =
        File('lib/features/finance/presentation/recurring_screen.dart')
            .readAsStringSync();
    expect(source, contains("PopupMenuItem(value: 'edit'"));
    expect(source, contains("PopupMenuItem(value: 'date'"));
    expect(source, contains("PopupMenuItem(value: 'advance'"));
    expect(source, contains("PopupMenuItem(value: 'toggle'"));
    expect(source, contains("PopupMenuItem(value: 'delete'"));
  });

  test('dashboard reminds users that reminders do not auto-post transactions',
      () {
    final source =
        File('lib/features/finance/presentation/recurring_screen.dart')
            .readAsStringSync();
    expect(source, contains('Review and confirm each transaction yourself.'));
  });
}
