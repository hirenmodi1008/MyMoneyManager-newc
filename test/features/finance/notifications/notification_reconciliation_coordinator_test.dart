import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/features/finance/notifications/notification_diagnostics.dart';
import 'package:my_money_manager/features/finance/notifications/notification_reconciliation_coordinator.dart';
import 'package:my_money_manager/features/finance/notifications/notification_operation_journal.dart';
import 'package:my_money_manager/features/finance/notifications/notification_schedule_planner.dart';

class _FakeGateway implements NotificationPlatformGateway {
  bool permission = true;
  int initializeCalls = 0;
  final Set<int> pending = {};
  final List<PlannedNotification> scheduled = [];
  final List<int> cancelled = [];
  int? failOnScheduleCall;
  int? failOnCancelId;
  bool silentlyDropScheduledRequests = false;
  int scheduleCalls = 0;

  @override
  Future<void> initialize() async {
    initializeCalls++;
  }

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> requestPermission() async => permission;

  @override
  Future<Set<int>> pendingIdsForProfile(String profileId) async => {...pending};

  @override
  Future<void> schedule(PlannedNotification notification) async {
    scheduleCalls++;
    if (scheduleCalls == failOnScheduleCall) {
      throw StateError('simulated schedule failure');
    }
    scheduled.add(notification);
    if (!silentlyDropScheduledRequests) {
      pending.add(notification.id);
    }
  }

  @override
  Future<void> cancel(int notificationId) async {
    if (notificationId == failOnCancelId) {
      throw StateError('simulated cancel failure');
    }
    cancelled.add(notificationId);
    pending.remove(notificationId);
  }
}

class _RecordingJournal implements NotificationOperationJournal {
  final List<String> events = [];
  bool failWrites = false;

  @override
  Future<void> record({
    required String profileId,
    required String operation,
    required String outcome,
    required DateTime occurredAt,
    int itemCount = 0,
  }) async {
    if (failWrites) throw StateError('simulated journal failure');
    events.add('$operation:$outcome:$itemCount');
  }
}

void main() {
  group('NotificationReconciliationCoordinator', () {
    final now = DateTime(2026, 12, 3, 8);
    final reminderId = NotificationSchedulePlanner.stableNotificationId(
      'reminder:profile-a:rent',
    );

    test('schedules desired notifications and cancels stale profile IDs',
        () async {
      final gateway = _FakeGateway()..pending.add(987654);
      final coordinator = NotificationReconciliationCoordinator(gateway);
      final plan = await coordinator.reconcile(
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
      expect(gateway.scheduled, hasLength(1));
      expect(gateway.scheduled.single.id, reminderId);
      expect(gateway.cancelled, [987654]);
      expect(plan.scheduledIds, {reminderId});
    });

    test('schedules desired IDs before cancelling stale IDs', () async {
      final gateway = _FakeGateway()..pending.add(987654);
      final coordinator = NotificationReconciliationCoordinator(gateway);
      await coordinator.reconcile(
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
      expect(gateway.scheduled, hasLength(1));
      expect(gateway.cancelled, [987654]);
    });

    test('keeps stale reminder when desired scheduling fails, allowing retry',
        () async {
      final gateway = _FakeGateway()
        ..pending.add(987654)
        ..failOnScheduleCall = 1;
      final coordinator = NotificationReconciliationCoordinator(gateway);
      final rules = <Map<String, Object?>>[
        {
          'id': 'rent',
          'is_active': 1,
          'next_due_at': DateTime(2026, 12, 3, 10).toIso8601String(),
        },
      ];
      const preferences = <String, Object?>{
        'enabled': 1,
        'lead_minutes': 15,
        'daily_summary_enabled': 0,
      };

      await expectLater(
        coordinator.reconcile(
          profileId: 'profile-a',
          now: now,
          preferences: preferences,
          rules: rules,
        ),
        throwsA(isA<StateError>()),
      );
      expect(gateway.cancelled, isEmpty);
      expect(gateway.pending, contains(987654));

      gateway.failOnScheduleCall = null;
      await coordinator.reconcile(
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
      expect(gateway.pending, contains(reminderId));
      expect(gateway.cancelled, [987654]);
    });

    test('records safe diagnostic events without exposing identifiers',
        () async {
      final gateway = _FakeGateway()..pending.add(987654);
      final diagnostics = NotificationDiagnostics();
      final coordinator = NotificationReconciliationCoordinator(
        gateway,
        diagnostics: diagnostics,
      );
      await coordinator.reconcile(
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

      expect(diagnostics.events.map((event) => event.operation),
          containsAll(['reconcile', 'permission_check', 'schedule', 'cancel']));
      expect(diagnostics.events.every((event) => event.itemCount >= 0), isTrue);
      expect(diagnostics.events.toString(), isNot(contains('profile-a')));
      expect(diagnostics.events.toString(), isNot(contains('rent')));
    });

    test(
        'fails verification when plugin silently drops a requested notification',
        () async {
      final gateway = _FakeGateway()..silentlyDropScheduledRequests = true;
      final diagnostics = NotificationDiagnostics();
      final coordinator = NotificationReconciliationCoordinator(
        gateway,
        diagnostics: diagnostics,
      );

      await expectLater(
        coordinator.reconcile(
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
        ),
        throwsA(isA<StateError>()),
      );

      expect(
        diagnostics.events
            .where((event) => event.operation == 'verify')
            .single
            .outcome,
        'failed',
      );
      expect(
        diagnostics.events
            .where((event) => event.operation == 'reconcile')
            .last
            .outcome,
        'failed',
      );
    });

    test('does not report success when stale cancellation fails', () async {
      final gateway = _FakeGateway()..pending.add(987654);
      gateway.failOnCancelId = 987654;
      final diagnostics = NotificationDiagnostics();
      final coordinator = NotificationReconciliationCoordinator(
        gateway,
        diagnostics: diagnostics,
      );

      await expectLater(
        coordinator.reconcile(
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
        ),
        throwsA(isA<StateError>()),
      );
      expect(gateway.pending, contains(987654));
      expect(
        diagnostics.events
            .where((event) => event.operation == 'cancel')
            .last
            .outcome,
        'failed',
      );
      expect(
        diagnostics.events
            .where((event) => event.operation == 'reconcile')
            .last
            .outcome,
        'failed',
      );
    });

    test('journal write failure does not block scheduling or verification',
        () async {
      final gateway = _FakeGateway();
      final journal = _RecordingJournal()..failWrites = true;
      final diagnostics = NotificationDiagnostics();
      final coordinator = NotificationReconciliationCoordinator(
        gateway,
        diagnostics: diagnostics,
        operationJournal: journal,
      );

      final plan = await coordinator.reconcile(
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
      expect(gateway.pending, {reminderId});
      expect(
        diagnostics.events.any(
          (event) => event.operation == 'journal' && event.outcome == 'failed',
        ),
        isTrue,
      );
      expect(
        diagnostics.events
            .where((event) => event.operation == 'verify')
            .single
            .outcome,
        'success',
      );
    });

    test('records explicit verification success in the operation journal',
        () async {
      final gateway = _FakeGateway();
      final journal = _RecordingJournal();
      final coordinator = NotificationReconciliationCoordinator(
        gateway,
        operationJournal: journal,
      );

      await coordinator.reconcile(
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

      expect(journal.events, contains('verify:success:1'));
    });

    test('does not schedule when permission is denied and clears owned IDs',
        () async {
      final gateway = _FakeGateway()
        ..permission = false
        ..pending.add(987654);
      final coordinator = NotificationReconciliationCoordinator(gateway);
      await coordinator.reconcile(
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
      expect(gateway.scheduled, isEmpty);
      expect(gateway.cancelled, containsAll({987654, reminderId}));
    });
  });
}
