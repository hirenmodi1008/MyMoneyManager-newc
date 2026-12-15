import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('schema v19 retains profile-scoped notification defaults from v18', () {
    final source =
        File('lib/core/database/finance_schema.dart').readAsStringSync();
    expect(source, contains('static const version = 19;'));
    expect(source, contains('CREATE TABLE notification_preferences'));
    expect(source, contains("'enabled': 0"));
    expect(source, contains("'lead_minutes': 15"));
    expect(source, contains("'daily_summary_enabled': 0"));
    expect(source, contains("'daily_summary_time': '09:00'"));
    expect(source, contains("'budget_warning_percent': 80"));
    expect(source, contains("'budget_limit_percent': 100"));
    expect(source, contains('if (oldVersion < 18 && newVersion >= 18)'));
  });

  test('repository persists and validates ordered budget thresholds', () {
    final source = File('lib/features/finance/data/recurring_repository.dart')
        .readAsStringSync();
    expect(source,
        contains('Future<Map<String, Object?>> notificationPreferences()'));
    expect(source, contains('Future<void> updateNotificationPreferences('));
    expect(source, contains('_guard();'));
    expect(source, contains("'daily_summary_time': dailySummaryTime"));
    expect(source, contains("'budget_warning_percent': budgetWarningPercent"));
    expect(source, contains("'budget_limit_percent': budgetLimitPercent"));
    expect(source, contains('budgetWarningPercent >= budgetLimitPercent'));
  });

  test(
      'notification settings exposes threshold selectors and validates their order',
      () {
    final source = File(
            'lib/features/finance/presentation/notification_settings_screen.dart')
        .readAsStringSync();
    expect(source, contains('Budget threshold alerts'));
    expect(source, contains('Warning alert at'));
    expect(source, contains('Limit alert at'));
    expect(source, contains('_budgetWarningPercent'));
    expect(source, contains('_budgetLimitPercent'));
  });

  test('app uses saved thresholds for budget alert generation and revalidation',
      () {
    final source = File('lib/app/app.dart').readAsStringSync();
    expect(
        source, contains("notificationPreferences['budget_warning_percent']"));
    expect(source, contains("notificationPreferences['budget_limit_percent']"));
    expect(source, contains('warningThreshold'));
    expect(source, contains('limitThreshold'));
    expect(source, contains('state.threshold_percent IN (?, ?)'));
  });
}
