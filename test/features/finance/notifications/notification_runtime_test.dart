import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/features/finance/notifications/notification_runtime.dart';
import 'package:my_money_manager/features/finance/notifications/notification_schedule_planner.dart';

class _RuntimeGateway implements NotificationPlatformGateway {
  bool permission = true;
  int permissionRequests = 0;
  int initializeCalls = 0;
  final Map<int, String> pendingProfiles = {};
  final List<int> cancelled = [];
  final List<PlannedNotification> scheduled = [];

  @override
  Future<void> initialize() async {
    initializeCalls++;
  }

  @override
  Future<bool> hasPermission() async => permission;
  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permission;
  }

  @override
  Future<Set<int>> pendingIdsForProfile(String profileId) async =>
      pendingProfiles.entries
          .where((entry) => entry.value == profileId)
          .map((entry) => entry.key)
          .toSet();
  @override
  Future<void> schedule(PlannedNotification notification) async {
    scheduled.add(notification);
    pendingProfiles[notification.id] = notification.payload['profile_id']!;
  }

  @override
  Future<void> cancel(int notificationId) async {
    cancelled.add(notificationId);
    pendingProfiles.remove(notificationId);
  }
}

void main() {
  group('NotificationRuntime', () {
    test('activation initializes and reconciles without prompting permission',
        () async {
      final gateway = _RuntimeGateway();
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => NotificationProfileSnapshot(
          rules: [
            {
              'id': 'rent',
              'is_active': 1,
              'next_due_at': DateTime.now()
                  .add(const Duration(days: 2))
                  .toUtc()
                  .toIso8601String(),
            },
          ],
          preferences: {
            'enabled': 1,
            'lead_minutes': 15,
            'daily_summary_enabled': 0
          },
        ),
      );

      await runtime.activateProfile('profile-a');

      expect(runtime.activeProfileId, 'profile-a');
      expect(gateway.initializeCalls, 1);
      expect(gateway.permissionRequests, 0);
      expect(gateway.scheduled, hasLength(1));
    });

    test('budget alert is acknowledged only after OS pending state confirms it',
        () async {
      final gateway = _RuntimeGateway();
      final acknowledged = <Map<String, String>>[];
      final due = DateTime.now().add(const Duration(minutes: 1));
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => NotificationProfileSnapshot(
          rules: [
            {
              'id': 'budget:groceries:2026-12-01:80',
              'is_active': 1,
              'next_due_at': due.toUtc().toIso8601String(),
              'reminder_kind': 'budget_threshold',
              'budget_id': 'groceries',
              'period_start': '2026-12-01',
              'threshold_percent': 80,
            },
          ],
          preferences: {
            'enabled': 1,
            'lead_minutes': 15,
            'daily_summary_enabled': 0,
          },
          acknowledgeBudgetAlerts: (alerts) async =>
              acknowledged.addAll(alerts),
        ),
      );

      await runtime.activateProfile('profile-a');

      expect(acknowledged, [
        {
          'budget_id': 'groceries',
          'period_start': '2026-12-01',
          'threshold_percent': '80',
        },
      ]);
    });

    test('pending inspection reports only OS-listed state, not delivery',
        () async {
      final gateway = _RuntimeGateway();
      final due = DateTime.now().add(const Duration(days: 2));
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => NotificationProfileSnapshot(
          rules: [
            {
              'id': 'rent',
              'is_active': 1,
              'next_due_at': due.toUtc().toIso8601String(),
            },
          ],
          preferences: {
            'enabled': 1,
            'lead_minutes': 15,
            'daily_summary_enabled': 0,
          },
        ),
      );

      await runtime.activateProfile('profile-a');
      final statuses = await runtime.inspectPendingSchedule();

      expect(statuses, hasLength(1));
      expect(statuses.single.kind, 'recurring_reminder');
      expect(statuses.single.isPending, isTrue);
      expect(statuses.single.scheduledAt, isNotNull);
    });

    test('pending inspection marks absent OS request as not pending', () async {
      final gateway = _RuntimeGateway();
      final due = DateTime.now().add(const Duration(days: 2));
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => NotificationProfileSnapshot(
          rules: [
            {
              'id': 'rent',
              'is_active': 1,
              'next_due_at': due.toUtc().toIso8601String(),
            },
          ],
          preferences: {
            'enabled': 1,
            'lead_minutes': 15,
            'daily_summary_enabled': 0,
          },
        ),
      );

      await runtime.activateProfile('profile-a');
      gateway.pendingProfiles.clear();
      final statuses = await runtime.inspectPendingSchedule();

      expect(statuses, hasLength(1));
      expect(statuses.single.isPending, isFalse);
      expect(statuses.single.scheduledAt, isNotNull);
    });

    test(
        'queued budget alert appears in pending inspection without rescheduling',
        () async {
      final gateway = _RuntimeGateway();
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => const NotificationProfileSnapshot(
          rules: [
            {
              'id': 'budget:groceries:2026-12-01:80',
              'is_active': 1,
              'budget_alert_queued': true,
              'reminder_kind': 'budget_threshold',
            },
          ],
          preferences: {
            'enabled': 1,
            'lead_minutes': 15,
            'daily_summary_enabled': 0,
          },
        ),
      );
      final id = NotificationSchedulePlanner.stableNotificationId(
        'reminder:profile-a:budget:groceries:2026-12-01:80',
      );
      gateway.pendingProfiles[id] = 'profile-a';

      await runtime.activateProfile('profile-a');
      final statuses = await runtime.inspectPendingSchedule();

      expect(statuses, hasLength(1));
      expect(statuses.single.kind, 'budget_threshold');
      expect(statuses.single.isPending, isTrue);
      expect(gateway.scheduled, isEmpty);
    });

    test('denied notification permission does not acknowledge budget alerts',
        () async {
      final gateway = _RuntimeGateway()..permission = false;
      var acknowledged = false;
      final due = DateTime.now().add(const Duration(minutes: 1));
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => NotificationProfileSnapshot(
          rules: [
            {
              'id': 'budget:groceries:2026-12-01:100',
              'is_active': 1,
              'next_due_at': due.toUtc().toIso8601String(),
              'reminder_kind': 'budget_threshold',
              'budget_id': 'groceries',
              'period_start': '2026-12-01',
              'threshold_percent': 100,
            },
          ],
          preferences: {
            'enabled': 1,
            'lead_minutes': 15,
            'daily_summary_enabled': 0,
          },
          acknowledgeBudgetAlerts: (_) async => acknowledged = true,
        ),
      );

      await runtime.activateProfile('profile-a');

      expect(acknowledged, isFalse);
      expect(gateway.scheduled, isEmpty);
    });

    test('profile switch cancels only the previous profile notifications',
        () async {
      final gateway = _RuntimeGateway();
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => const NotificationProfileSnapshot(
          rules: [],
          preferences: {'enabled': 0, 'daily_summary_enabled': 0},
        ),
      );
      final oldId = NotificationSchedulePlanner.stableNotificationId(
        'daily-summary:profile-a',
      );
      gateway.pendingProfiles[oldId] = 'profile-a';
      final otherId = NotificationSchedulePlanner.stableNotificationId(
        'daily-summary:profile-c',
      );
      gateway.pendingProfiles[otherId] = 'profile-c';

      await runtime.activateProfile('profile-a');
      await runtime.activateProfile('profile-b');

      expect(gateway.cancelled, contains(oldId));
      expect(gateway.pendingProfiles[otherId], 'profile-c');
      expect(runtime.activeProfileId, 'profile-b');
    });

    test('suspending a locked profile preserves scheduled reminders', () async {
      final gateway = _RuntimeGateway();
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => NotificationProfileSnapshot(
          rules: [
            {
              'id': 'rent',
              'is_active': 1,
              'next_due_at': DateTime.now()
                  .add(const Duration(days: 2))
                  .toUtc()
                  .toIso8601String(),
            },
          ],
          preferences: {
            'enabled': 1,
            'lead_minutes': 15,
            'daily_summary_enabled': 0
          },
        ),
      );

      await runtime.activateProfile('profile-a');
      final scheduledId = gateway.scheduled.single.id;
      await runtime.suspendProfile('profile-a');

      expect(runtime.activeProfileId, isNull);
      expect(gateway.pendingProfiles.containsKey(scheduledId), isTrue);
      expect(gateway.cancelled, isEmpty);
    });

    test('switching from a suspended profile cancels only its reminders',
        () async {
      final gateway = _RuntimeGateway();
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => NotificationProfileSnapshot(
          rules: [
            {
              'id': 'rent',
              'is_active': 1,
              'next_due_at': DateTime.now()
                  .add(const Duration(days: 2))
                  .toUtc()
                  .toIso8601String(),
            },
          ],
          preferences: {
            'enabled': 1,
            'lead_minutes': 15,
            'daily_summary_enabled': 0
          },
        ),
      );
      final profileAId = NotificationSchedulePlanner.stableNotificationId(
        'reminder:profile-a:rent',
      );
      final profileCId = NotificationSchedulePlanner.stableNotificationId(
        'reminder:profile-c:rent',
      );
      gateway.pendingProfiles[profileCId] = 'profile-c';

      await runtime.activateProfile('profile-a');
      await runtime.suspendProfile('profile-a');
      await runtime.activateProfile('profile-b');

      expect(gateway.cancelled, contains(profileAId));
      expect(gateway.pendingProfiles[profileCId], 'profile-c');
      expect(runtime.activeProfileId, 'profile-b');
    });

    test('app resume reloads active profile and reconciles its schedule',
        () async {
      var snapshotLoads = 0;
      final gateway = _RuntimeGateway();
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async {
          snapshotLoads++;
          return NotificationProfileSnapshot(
            rules: [
              {
                'id': 'rent',
                'is_active': 1,
                'next_due_at': DateTime.now()
                    .add(const Duration(days: 2))
                    .toUtc()
                    .toIso8601String(),
              },
            ],
            preferences: {
              'enabled': 1,
              'lead_minutes': 15,
              'daily_summary_enabled': 0,
              'daily_summary_time': '09:00',
            },
          );
        },
      );

      await runtime.activateProfile('profile-a');
      final initialLoadCount = snapshotLoads;
      final initialScheduleCount = gateway.scheduled.length;
      await runtime.onAppResumed();

      expect(snapshotLoads, initialLoadCount + 1);
      expect(gateway.scheduled.length, greaterThan(initialScheduleCount));
      final firstRunIds = gateway.scheduled
          .take(initialScheduleCount)
          .map((item) => item.id)
          .toSet();
      final resumedRunIds = gateway.scheduled
          .skip(initialScheduleCount)
          .map((item) => item.id)
          .toSet();
      expect(resumedRunIds, firstRunIds);
    });

    test('permission is requested only through explicit method', () async {
      final gateway = _RuntimeGateway()..permission = false;
      final runtime = NotificationRuntime(
        gateway: gateway,
        loadSnapshot: (_) async => const NotificationProfileSnapshot(
          rules: [],
          preferences: {'enabled': 0, 'daily_summary_enabled': 0},
        ),
      );

      await runtime.activateProfile('profile-a');
      expect(gateway.permissionRequests, 0);
      expect(await runtime.requestPermission(), isFalse);
      expect(gateway.permissionRequests, 1);
    });
  });
}
