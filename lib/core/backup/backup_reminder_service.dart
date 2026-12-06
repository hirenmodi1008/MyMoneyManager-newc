import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../features/finance/notifications/flutter_local_notifications_gateway.dart';
import '../../features/finance/notifications/notification_schedule_planner.dart';

enum BackupReminderCadence { weekly, monthly }

/// Schedules local reminders to create a backup manually.
///
/// This intentionally does not run backup export or access credentials in the
/// background. A reminder is not an automatic Google Drive backup.
class BackupReminderService {
  BackupReminderService({
    NotificationPlatformGateway? gateway,
  }) : _gateway = gateway ?? FlutterLocalNotificationsGateway();

  final NotificationPlatformGateway _gateway;

  Future<void> configure({
    required String profileId,
    required BackupReminderCadence cadence,
    required int hour,
    required int minute,
  }) async {
    _validate(profileId, hour, minute);
    await _gateway.initialize();
    var permitted = await _gateway.hasPermission();
    if (!permitted) permitted = await _gateway.requestPermission();
    if (!permitted) {
      throw StateError('Notification permission was not granted.');
    }

    final previous = await readConfig(profileId);
    final previousIds = (previous?['notification_ids'] as List?)
            ?.whereType<num>()
            .map((value) => value.toInt())
            .toSet() ??
        <int>{};
    for (final id in previousIds) {
      await _gateway.cancel(id);
    }

    final now = DateTime.now();
    final schedules = <PlannedNotification>[];
    for (var index = 1; index <= 12; index++) {
      final date = cadence == BackupReminderCadence.weekly
          ? DateTime(now.year, now.month, now.day + (7 * index), hour, minute)
          : _monthlyDate(now, index, hour, minute);
      if (!date.isAfter(now)) continue;
      final dateKey = [
        date.year.toString().padLeft(4, '0'),
        date.month.toString().padLeft(2, '0'),
        date.day.toString().padLeft(2, '0'),
      ].join('-');
      final key = 'backup-reminder:$profileId:$dateKey';
      schedules.add(PlannedNotification(
        id: NotificationSchedulePlanner.stableNotificationId(key),
        scheduledAt: date,
        kind: 'backup_reminder',
        payload: {
          'profile_id': profileId,
          'kind': 'backup_reminder',
          'date': dateKey,
        },
      ));
    }

    for (final item in schedules) {
      await _gateway.schedule(item);
    }
    await _writeConfig(profileId, {
      'enabled': true,
      'cadence': cadence.name,
      'hour': hour,
      'minute': minute,
      'notification_ids': schedules.map((item) => item.id).toList(),
    });
  }

  Future<void> cancel(String profileId) async {
    if (profileId.trim().isEmpty) {
      throw ArgumentError.value(profileId, 'profileId');
    }
    final file = await _configFile();
    if (!await file.exists()) return;
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is Map<String, dynamic>) {
      final config = decoded[profileId];
      if (config is Map && config['notification_ids'] is List) {
        await _gateway.initialize();
        for (final rawId in config['notification_ids'] as List) {
          if (rawId is num) await _gateway.cancel(rawId.toInt());
        }
      }
      decoded.remove(profileId);
      await file.writeAsString(jsonEncode(decoded), flush: true);
    }
  }

  Future<Map<String, Object?>?> readConfig(String profileId) async {
    final file = await _configFile();
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup reminder settings are invalid.');
    }
    final config = decoded[profileId];
    if (config is! Map) return null;
    return Map<String, Object?>.from(config);
  }

  DateTime _monthlyDate(DateTime now, int monthOffset, int hour, int minute) {
    final firstOfTargetMonth = DateTime(now.year, now.month + monthOffset, 1);
    final lastDay = DateTime(
      firstOfTargetMonth.year,
      firstOfTargetMonth.month + 1,
      0,
    ).day;
    final day = now.day > lastDay ? lastDay : now.day;
    return DateTime(
      firstOfTargetMonth.year,
      firstOfTargetMonth.month,
      day,
      hour,
      minute,
    );
  }

  Future<void> _writeConfig(
    String profileId,
    Map<String, Object?> config,
  ) async {
    final file = await _configFile();
    Map<String, dynamic> all = {};
    if (await file.exists()) {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) all = decoded;
    }
    all[profileId] = config;
    await file.writeAsString(jsonEncode(all), flush: true);
  }

  Future<File> _configFile() async {
    final directory = await getApplicationDocumentsDirectory();
    return File(p.join(directory.path, 'backup_reminder_settings.json'));
  }

  void _validate(String profileId, int hour, int minute) {
    if (profileId.trim().isEmpty ||
        profileId.contains('/') ||
        profileId.contains(r'\') ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      throw ArgumentError('Invalid backup reminder settings.');
    }
  }
}
