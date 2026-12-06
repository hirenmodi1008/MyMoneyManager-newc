import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/features/finance/notifications/notification_schedule_planner.dart';

void main() {
  group('NotificationSchedulePlanner', () {
    final now = DateTime(2026, 12, 3, 8);

    test('plans a future reminder at due time minus configured lead time', () {
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 1,
          'lead_minutes': 15,
          'daily_summary_enabled': 0
        },
        rules: [
          {
            'id': 'rent',
            'is_active': 1,
            'next_due_at': DateTime(2026, 12, 3, 10).toIso8601String(),
          },
        ],
      );

      expect(plan.schedules, hasLength(1));
      expect(plan.schedules.single.scheduledAt, DateTime(2026, 12, 3, 9, 45));
      expect(plan.schedules.single.kind, 'recurring_reminder');
      expect(plan.schedules.single.payload,
          {'profile_id': 'profile-a', 'rule_id': 'rent'});
    });

    test('disabled notifications and inactive rules are not scheduled', () {
      final previouslyScheduledIds = {
        NotificationSchedulePlanner.stableNotificationId(
            'reminder:profile-a:disabled'),
        NotificationSchedulePlanner.stableNotificationId(
            'reminder:profile-a:paused'),
      };
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        previouslyScheduledIds: previouslyScheduledIds,
        preferences: {
          'enabled': 0,
          'lead_minutes': 15,
          'daily_summary_enabled': 0
        },
        rules: [
          {
            'id': 'disabled',
            'is_active': 1,
            'next_due_at': DateTime(2026, 12, 3, 10).toIso8601String()
          },
          {
            'id': 'paused',
            'is_active': 0,
            'next_due_at': DateTime(2026, 12, 3, 10).toIso8601String()
          },
        ],
      );
      expect(plan.schedules, isEmpty);
      expect(plan.managedIds, hasLength(2));
      expect(plan.cancellationIds, previouslyScheduledIds);
    });

    test('past reminder time is omitted from desired schedules', () {
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 1,
          'lead_minutes': 60,
          'daily_summary_enabled': 0
        },
        rules: [
          {
            'id': 'already-due',
            'is_active': 1,
            'next_due_at': DateTime(2026, 12, 3, 8, 30).toIso8601String()
          },
        ],
      );
      expect(plan.schedules, isEmpty);
    });

    test('daily summary schedules tomorrow when today time has passed', () {
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 0,
          'lead_minutes': 15,
          'daily_summary_enabled': 1,
          'daily_summary_time': '07:30',
        },
        rules: const [],
      );
      expect(plan.schedules, hasLength(30));
      expect(plan.schedules.first.kind, 'daily_summary');
      expect(plan.schedules.first.scheduledAt, DateTime(2026, 12, 4, 7, 30));
      expect(plan.schedules.last.scheduledAt, DateTime(2027, 1, 2, 7, 30));
      expect(plan.schedules.map((item) => item.id).toSet(), hasLength(30));
    });

    test('daily summary uses a distinct stable ID for each local calendar day',
        () {
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 0,
          'lead_minutes': 15,
          'daily_summary_enabled': 1,
          'daily_summary_time': '09:00',
        },
        rules: const [],
      );

      expect(plan.schedules, hasLength(31));
      expect(plan.schedules.first.scheduledAt, DateTime(2026, 12, 3, 9));
      expect(plan.schedules.first.payload['date'], '2026-12-03');
      expect(plan.schedules.last.scheduledAt, DateTime(2027, 1, 2, 9));
      expect(plan.schedules.map((item) => item.id).toSet(), hasLength(31));
    });

    test('disabling daily summary cancels prior rolling summary IDs', () {
      final oldId = NotificationSchedulePlanner.stableNotificationId(
        'daily-summary:profile-a:2026-12-04',
      );
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 0,
          'lead_minutes': 15,
          'daily_summary_enabled': 0,
          'daily_summary_time': '09:00',
        },
        rules: const [],
        previouslyScheduledIds: {oldId},
      );

      expect(plan.schedules, isEmpty);
      expect(plan.cancellationIds, contains(oldId));
    });

    test('previously scheduled IDs allow cancellation after a rule was deleted',
        () {
      final deletedRuleId = NotificationSchedulePlanner.stableNotificationId(
        'reminder:profile-a:deleted-rule',
      );
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 1,
          'lead_minutes': 15,
          'daily_summary_enabled': 0
        },
        rules: const [],
        previouslyScheduledIds: {deletedRuleId},
      );
      expect(plan.cancellationIds, contains(deletedRuleId));
    });

    test('UTC due instants remain the same instant when planned in local time',
        () {
      final dueUtc = DateTime.utc(2027, 3, 14, 7, 0);
      final nowUtc = DateTime.utc(2027, 3, 14, 5, 0);
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-timezone',
        now: nowUtc,
        preferences: {
          'enabled': 1,
          'lead_minutes': 15,
          'daily_summary_enabled': 0,
        },
        rules: [
          {
            'id': 'absolute-due',
            'is_active': 1,
            'next_due_at': dueUtc.toIso8601String(),
          },
        ],
      );

      expect(plan.schedules, hasLength(1));
      expect(
        plan.schedules.single.scheduledAt.toUtc(),
        dueUtc.subtract(const Duration(minutes: 15)),
      );
    });

    test(
        'daily summaries use calendar dates and retain configured local wall time',
        () {
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-timezone',
        now: DateTime(2027, 3, 1, 8, 0),
        preferences: {
          'enabled': 0,
          'lead_minutes': 15,
          'daily_summary_enabled': 1,
          'daily_summary_time': '09:30',
        },
        rules: const [],
      );

      expect(plan.schedules, hasLength(31));
      for (var index = 0; index < plan.schedules.length; index++) {
        final scheduledAt = plan.schedules[index].scheduledAt;
        expect(scheduledAt.hour, 9);
        expect(scheduledAt.minute, 30);
        final expectedDate = DateTime(2027, 3, 1 + index);
        expect(
          '${scheduledAt.year}-${scheduledAt.month}-${scheduledAt.day}',
          '${expectedDate.year}-${expectedDate.month}-${expectedDate.day}',
        );
      }
    });

    test('plans ledger due-date reminder with generic entry reference', () {
      final due = DateTime(2026, 12, 3, 10);
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 1,
          'lead_minutes': 30,
          'daily_summary_enabled': 0,
        },
        rules: [
          {
            'id': 'ledger:entry-42',
            'is_active': 1,
            'next_due_at': due.toIso8601String(),
            'reminder_kind': 'ledger_due',
          },
        ],
      );

      expect(plan.schedules, hasLength(1));
      expect(plan.schedules.single.kind, 'ledger_due');
      expect(plan.schedules.single.scheduledAt,
          due.subtract(const Duration(minutes: 30)));
      expect(plan.schedules.single.payload, {
        'profile_id': 'profile-a',
        'rule_id': 'ledger:entry-42',
        'entry_id': 'entry-42',
      });
    });

    test('ledger due reminders obey the same profile enable switch', () {
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 0,
          'lead_minutes': 15,
          'daily_summary_enabled': 0,
        },
        rules: [
          {
            'id': 'ledger:entry-42',
            'is_active': 1,
            'next_due_at': DateTime(2026, 12, 3, 10).toIso8601String(),
            'reminder_kind': 'ledger_due',
          },
        ],
      );
      expect(plan.schedules, isEmpty);
    });

    test(
        'budget threshold alert schedules at its instant without reminder lead time',
        () {
      final due = now.add(const Duration(minutes: 1));
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 1,
          'lead_minutes': 1440,
          'daily_summary_enabled': 0,
        },
        rules: [
          {
            'id': 'budget:food:2026-12-01T00:00:00.000Z:80',
            'is_active': 1,
            'next_due_at': due.toIso8601String(),
            'reminder_kind': 'budget_threshold',
            'budget_id': 'food',
            'period_start': '2026-12-01T00:00:00.000Z',
            'threshold_percent': 80,
            'budget_name': 'Food',
            'currency_code': 'INR',
            'spent_minor': 80000,
            'limit_minor': 100000,
          },
        ],
      );

      expect(plan.schedules, hasLength(1));
      expect(plan.schedules.single.kind, 'budget_threshold');
      expect(plan.schedules.single.scheduledAt, due);
      expect(plan.schedules.single.payload['threshold_percent'], '80');
      expect(plan.schedules.single.payload['budget_id'], 'food');
      expect(plan.schedules.single.payload, isNot(contains('currency_code')));
      expect(plan.schedules.single.payload, isNot(contains('spent_minor')));
      expect(
          plan.schedules.single.id,
          NotificationSchedulePlanner.stableNotificationId(
            'reminder:profile-a:budget:food:2026-12-01T00:00:00.000Z:80',
          ));
    });

    test(
        'queued budget alert is retained without rescheduling while OS still has it',
        () {
      const ruleId = 'budget:food:2026-12-01:80';
      final notificationId = NotificationSchedulePlanner.stableNotificationId(
        'reminder:profile-a:$ruleId',
      );
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 1,
          'lead_minutes': 15,
          'daily_summary_enabled': 0,
        },
        rules: const [
          {
            'id': ruleId,
            'is_active': 1,
            'reminder_kind': 'budget_threshold',
            'budget_alert_queued': true,
          },
        ],
        previouslyScheduledIds: {notificationId},
      );

      expect(plan.schedules, isEmpty);
      expect(plan.retainedIds, contains(notificationId));
      expect(plan.desiredIds, contains(notificationId));
      expect(plan.cancellationIds, isNot(contains(notificationId)));
    });

    test('queued budget alert is not recreated after OS no longer has it', () {
      const ruleId = 'budget:food:2026-12-01:80';
      final plan = NotificationSchedulePlanner.build(
        profileId: 'profile-a',
        now: now,
        preferences: {
          'enabled': 1,
          'lead_minutes': 15,
          'daily_summary_enabled': 0,
        },
        rules: const [
          {
            'id': ruleId,
            'is_active': 1,
            'reminder_kind': 'budget_threshold',
            'budget_alert_queued': true,
          },
        ],
      );

      expect(plan.schedules, isEmpty);
      expect(plan.retainedIds, isEmpty);
      expect(plan.desiredIds, isEmpty);
      expect(plan.cancellationIds, isEmpty);
    });

    test('notification IDs are stable and differ by profile namespace', () {
      final first = NotificationSchedulePlanner.stableNotificationId(
          'reminder:profile-a:rent');
      final repeated = NotificationSchedulePlanner.stableNotificationId(
          'reminder:profile-a:rent');
      final otherProfile = NotificationSchedulePlanner.stableNotificationId(
          'reminder:profile-b:rent');
      expect(first, repeated);
      expect(first, isNot(otherProfile));
      expect(first, inInclusiveRange(0, 0x7fffffff));
    });
  });
}
