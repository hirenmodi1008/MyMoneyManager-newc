import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'notification_schedule_planner.dart';

/// Native local-notification adapter for Android and iOS.
///
/// Call [initialize] during app startup. Permission requests are deliberately
/// separate and must only be triggered by an explicit user action.
class FlutterLocalNotificationsGateway implements NotificationPlatformGateway {
  FlutterLocalNotificationsGateway({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    // Scheduling uses absolute instants converted to UTC. Initialize the IANA
    // database before constructing TZDateTime values.
    tz_data.initializeTimeZones();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_stat_notification'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    final result = await _plugin.initialize(settings);
    if (result != true) {
      throw StateError('Local notification plugin initialization failed.');
    }
    _initialized = true;
  }

  void _requireInitialized() {
    if (!_initialized) {
      throw StateError('Initialize the notification gateway before use.');
    }
  }

  @override
  Future<bool> hasPermission() async {
    _requireInitialized();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final enabled = await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.areNotificationsEnabled();
      return enabled ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final status = await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.checkPermissions();
      return status?.isEnabled ?? false;
    }
    return false;
  }

  @override
  Future<bool> requestPermission() async {
    _requireInitialized();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final granted = await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      return granted ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final granted = await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: false, sound: true);
      return granted ?? false;
    }
    return false;
  }

  @override
  Future<Set<int>> pendingIdsForProfile(String profileId) async {
    _requireInitialized();
    final pending = await _plugin.pendingNotificationRequests();
    final ids = <int>{};
    for (final request in pending) {
      final rawPayload = request.payload;
      if (rawPayload == null || rawPayload.isEmpty) continue;
      try {
        final decoded = jsonDecode(rawPayload);
        if (decoded is Map && decoded['profile_id'] == profileId) {
          ids.add(request.id);
        }
      } on FormatException {
        // Ignore notifications created by another feature or older payloads.
      }
    }
    return ids;
  }

  @override
  Future<void> schedule(PlannedNotification notification) async {
    _requireInitialized();
    final isSummary = notification.kind == 'daily_summary';
    final isBackupReminder = notification.kind == 'backup_reminder';
    final isLedgerDue = notification.kind == 'ledger_due';
    final isBudgetThreshold = notification.kind == 'budget_threshold';
    final threshold = notification.payload['threshold_percent'];
    final title = isBackupReminder
        ? 'Time to back up your finances'
        : isLedgerDue
            ? 'Ledger payment due'
            : isBudgetThreshold
                ? 'Budget limit alert'
                : isSummary
                    ? 'Reminder summary'
                    : 'Upcoming reminder';
    final body = isBackupReminder
        ? 'Open My Money Manager and create an encrypted profile backup.'
        : isLedgerDue
            ? 'A customer or supplier entry is approaching its due date. Open the app to review it.'
            : isBudgetThreshold
                ? 'A budget has reached $threshold% of its limit. Open My Money Manager to review it.'
                : isSummary
                    ? 'Check your due and overdue reminders.'
                    : 'You have a reminder coming up.';
    final details = NotificationDetails(
      android: const AndroidNotificationDetails(
        'mmm_recurring_reminders',
        'Recurring reminders',
        channelDescription: 'Notifications for upcoming recurring reminders',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
    );
    await _plugin.zonedSchedule(
      notification.id,
      title,
      body,
      tz.TZDateTime.from(notification.scheduledAt.toUtc(), tz.UTC),
      details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: jsonEncode(notification.payload),
    );
  }

  @override
  Future<void> cancel(int notificationId) async {
    _requireInitialized();
    await _plugin.cancel(notificationId);
  }
}
