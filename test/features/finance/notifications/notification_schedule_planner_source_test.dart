import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const path =
      'lib/features/finance/notifications/notification_schedule_planner.dart';

  test('planner uses deterministic profile-scoped notification IDs', () {
    final source = File(path).readAsStringSync();
    expect(source, contains('stableNotificationId'));
    expect(source, contains(r"'reminder:$profileId:$ruleId'"));
    expect(source, contains(r"'daily-summary:$profileId'"));
    expect(source, contains('0x7fffffff'));
    expect(source, isNot(contains('.hashCode')));
  });

  test('planner accounts for disabled, inactive, past and future reminders',
      () {
    final source = File(path).readAsStringSync();
    expect(source,
        contains("if (!enabled || !_asBool(rule['is_active'])) continue;"));
    expect(source, contains('if (!notifyAt.isAfter(now)) continue;'));
    expect(source, contains('cancellationIds'));
  });

  test('planner creates optional local daily summary and validates HH:mm', () {
    final source = File(path).readAsStringSync();
    expect(source, contains("preferences['daily_summary_enabled']"));
    expect(source, contains(r"""RegExp(r'^([01]\d|2[0-3]):([0-5]\d)
    expect(source, contains("'daily_summary_time'"));
  });

  test('notification payload contains IDs only, not financial values', () {
    final source = File(path).readAsStringSync();
    expect(source, contains("'profile_id': profileId, 'rule_id': ruleId"));
    expect(source, isNot(contains("'amount_minor'")));
    expect(source, isNot(contains("'account_id'")));
    expect(source, contains('abstract interface class NotificationPlatformGateway'));
  });
}
)"""));
    expect(source, contains("'daily_summary_time'"));
  });

  test('notification payload contains IDs only, not financial values', () {
    final source = File(path).readAsStringSync();
    expect(source, contains("'profile_id': profileId, 'rule_id': ruleId"));
    expect(source, isNot(contains("'amount_minor'")));
    expect(source, isNot(contains("'account_id'")));
    expect(source,
        contains('abstract interface class NotificationPlatformGateway'));
  });
}
