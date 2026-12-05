/// Platform-independent notification planning for recurring reminders.
/// This file does not request OS permissions or display notifications.
class PlannedNotification {
  const PlannedNotification({
    required this.id,
    required this.scheduledAt,
    required this.kind,
    required this.payload,
  });

  final int id;
  final DateTime scheduledAt;
  final String kind;
  final Map<String, String> payload;
}

class NotificationSchedulePlan {
  const NotificationSchedulePlan({
    required this.schedules,
    required this.managedIds,
    required this.previouslyScheduledIds,
    this.retainedIds = const {},
  });

  /// Notifications that should exist after reconciliation.
  final List<PlannedNotification> schedules;

  /// All IDs owned by this profile, including disabled or expired reminders.
  /// A platform adapter can cancel managed IDs not present in [schedules].
  final Set<int> managedIds;

  /// IDs persisted by the platform adapter from its previous reconciliation.
  final Set<int> previouslyScheduledIds;

  /// Already-pending one-shot alerts retained without rescheduling them.
  final Set<int> retainedIds;

  Set<int> get scheduledIds => schedules.map((item) => item.id).toSet();
  Set<int> get desiredIds => scheduledIds.union(retainedIds);
  Set<int> get cancellationIds =>
      managedIds.union(previouslyScheduledIds).difference(desiredIds);
}

class NotificationSchedulePlanner {
  const NotificationSchedulePlanner._();

  static NotificationSchedulePlan build({
    required String profileId,
    required List<Map<String, Object?>> rules,
    required Map<String, Object?> preferences,
    required DateTime now,
    Set<int> previouslyScheduledIds = const {},
  }) {
    if (profileId.trim().isEmpty) {
      throw ArgumentError.value(profileId, 'profileId', 'Must not be empty.');
    }

    final localNow = now.toLocal();
    final enabled = _asBool(preferences['enabled']);
    final leadMinutes = (preferences['lead_minutes'] as num?)?.toInt() ?? 15;
    if (!const [0, 5, 10, 15, 30, 60, 1440].contains(leadMinutes)) {
      throw ArgumentError.value(
          leadMinutes, 'leadMinutes', 'Unsupported lead time.');
    }

    final schedules = <PlannedNotification>[];
    final retainedIds = <int>{};
    final managedIds = <int>{};
    final idOwners = <int, String>{};

    void registerId(String key) {
      final id = stableNotificationId(key);
      final previous = idOwners[id];
      if (previous != null && previous != key) {
        throw StateError('Notification ID collision detected.');
      }
      idOwners[id] = key;
      managedIds.add(id);
    }

    for (final rule in rules) {
      final ruleId = rule['id']?.toString();
      if (ruleId == null || ruleId.isEmpty) continue;
      final key = 'reminder:$profileId:$ruleId';
      registerId(key);
      final notificationId = stableNotificationId(key);

      if (!enabled || !_asBool(rule['is_active'])) continue;
      if (rule['budget_alert_queued'] == true) {
        // Keep a one-shot alert pending until the OS removes it after delivery.
        // Do not re-schedule it on every app resume.
        if (previouslyScheduledIds.contains(notificationId)) {
          retainedIds.add(notificationId);
        }
        continue;
      }
      final dueRaw = rule['next_due_at']?.toString();
      if (dueRaw == null || dueRaw.isEmpty) continue;
      final parsedDue = DateTime.tryParse(dueRaw);
      if (parsedDue == null) continue;
      // Recurring due values are stored as UTC instants. Convert each instant
      // using the device's current timezone before applying the lead interval.
      // A resume reconciliation recalculates the pending OS instant after a
      // device timezone change.
      final dueLocal = parsedDue.toLocal();
      final reminderKind = rule['reminder_kind']?.toString();
      // Budget threshold alerts are already earned by recorded spending.
      // Schedule them at their requested instant rather than applying the
      // recurring-reminder lead interval.
      final notifyAt = reminderKind == 'budget_threshold'
          ? dueLocal
          : dueLocal.subtract(Duration(minutes: leadMinutes));
      if (!notifyAt.isAfter(localNow)) continue;

      final notificationKind = reminderKind == 'ledger_due'
          ? 'ledger_due'
          : reminderKind == 'budget_threshold'
              ? 'budget_threshold'
              : 'recurring_reminder';
      final payload = <String, String>{
        'profile_id': profileId,
        'rule_id': ruleId,
      };
      if (notificationKind == 'ledger_due') {
        payload['entry_id'] = ruleId.replaceFirst('ledger:', '');
      }
      if (notificationKind == 'budget_threshold') {
        for (final field in [
          'budget_id',
          'period_start',
          'threshold_percent',
        ]) {
          final value = rule[field]?.toString();
          if (value != null) payload[field] = value;
        }
      }
      schedules.add(PlannedNotification(
        id: notificationId,
        scheduledAt: notifyAt,
        kind: notificationKind,
        payload: payload,
      ));
    }

    if (_asBool(preferences['daily_summary_enabled'])) {
      final time = preferences['daily_summary_time']?.toString() ?? '09:00';
      final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(time);
      if (match == null) {
        throw ArgumentError.value(
            time, 'daily_summary_time', 'Expected HH:mm.');
      }
      final hour = int.parse(match.group(1)!);
      final minute = int.parse(match.group(2)!);

      // Build each target from local calendar components, not by adding a
      // fixed 24-hour duration. The device timezone rules for each target date
      // therefore determine its UTC instant across DST transitions. Rebuild
      // this rolling window on app resume after timezone changes.
      for (var dayOffset = 0; dayOffset <= 30; dayOffset++) {
        final summaryDate = DateTime(
          localNow.year,
          localNow.month,
          localNow.day + dayOffset,
        );
        final summaryAt = DateTime(
          summaryDate.year,
          summaryDate.month,
          summaryDate.day,
          hour,
          minute,
        );
        if (!summaryAt.isAfter(localNow)) continue;

        final dateKey = [
          summaryDate.year.toString().padLeft(4, '0'),
          summaryDate.month.toString().padLeft(2, '0'),
          summaryDate.day.toString().padLeft(2, '0'),
        ].join('-');
        final summaryKey = 'daily-summary:$profileId:$dateKey';
        registerId(summaryKey);
        schedules.add(PlannedNotification(
          id: stableNotificationId(summaryKey),
          scheduledAt: summaryAt,
          kind: 'daily_summary',
          payload: {
            'profile_id': profileId,
            'summary': 'due_reminders',
            'date': dateKey,
          },
        ));
      }
    } else {
      // Keep the legacy ID managed so upgrades can remove the previous
      // planner's single scheduled daily summary.
      registerId('daily-summary:$profileId');
    }

    schedules.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return NotificationSchedulePlan(
      schedules: List.unmodifiable(schedules),
      managedIds: Set.unmodifiable(managedIds),
      previouslyScheduledIds: Set.unmodifiable(previouslyScheduledIds),
      retainedIds: Set.unmodifiable(retainedIds),
    );
  }

  static bool _asBool(Object? value) => value == true || value == 1;

  /// Stable 31-bit CRC-32 ID. Unlike runtime string hash functions, this is repeatable
  /// across app launches and includes the profile namespace in its input.
  static int stableNotificationId(String key) {
    var crc = 0xffffffff;
    for (final byte in key.codeUnits) {
      crc ^= byte;
      for (var bit = 0; bit < 8; bit++) {
        crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
      }
    }
    return (crc ^ 0xffffffff) & 0x7fffffff;
  }
}

/// Contract for a future Flutter/local-notifications adapter.
/// Implementations must keep permission prompting explicit and user initiated.
abstract interface class NotificationPlatformGateway {
  Future<void> initialize();
  Future<bool> hasPermission();
  Future<bool> requestPermission();
  Future<Set<int>> pendingIdsForProfile(String profileId);
  Future<void> schedule(PlannedNotification notification);
  Future<void> cancel(int notificationId);
}
