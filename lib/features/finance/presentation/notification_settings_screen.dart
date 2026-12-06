import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import 'package:go_router/go_router.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/profiles/profile_id.dart';
import '../data/recurring_repository.dart';

class NotificationSettingsScreen extends StatefulWidget {
  NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _saving = false;
  bool _enabled = false;
  bool _dailySummaryEnabled = false;
  bool? _permission;
  int _leadMinutes = 15;
  int _budgetWarningPercent = 80;
  int _budgetLimitPercent = 100;
  TimeOfDay _summaryTime = TimeOfDay(hour: 9, minute: 0);
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && !_loading) {
      _refreshPermissionStatus();
    }
  }

  Future<void> _refreshPermissionStatus() async {
    try {
      final permission = await ProfileAccessScope.of(context)
          .notificationRuntime
          .hasNotificationPermission();
      if (!mounted) return;
      setState(() => _permission = permission);
    } catch (_) {
      // Keep the last known state visible. The diagnostics history will
      // contain reconciliation failures where the runtime could inspect them.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _load();
  }

  Future<void> _load() async {
    try {
      final scope = ProfileAccessScope.of(context);
      final database = scope.databaseSession.activeDatabaseHandle;
      if (scope.databaseSession.activeProfileId == null || database == null) {
        throw StateError(
            'Select and unlock a profile to manage notifications.');
      }
      final rows = await database.query(
        'notification_preferences',
        where: 'id = ?',
        whereArgs: [1],
        limit: 1,
      );
      if (rows.isEmpty)
        throw StateError('Notification preferences are missing.');
      final row = rows.first;
      final time = (row['daily_summary_time'] as String?) ?? '09:00';
      final parts = time.split(':');
      final permission =
          await scope.notificationRuntime.hasNotificationPermission();
      if (!mounted) return;
      setState(() {
        _enabled = (row['enabled'] as num).toInt() == 1;
        _leadMinutes = (row['lead_minutes'] as num).toInt();
        _budgetWarningPercent =
            (row['budget_warning_percent'] as num?)?.toInt() ?? 80;
        _budgetLimitPercent =
            (row['budget_limit_percent'] as num?)?.toInt() ?? 100;
        _dailySummaryEnabled =
            (row['daily_summary_enabled'] as num).toInt() == 1;
        _summaryTime = TimeOfDay(
          hour: int.parse(parts[0]),
          minute: int.parse(parts[1]),
        );
        _permission = permission;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final scope = ProfileAccessScope.of(context);
      final database = scope.databaseSession.activeDatabaseHandle;
      final profileId = scope.databaseSession.activeProfileId?.value;
      if (database == null || profileId == null) {
        throw StateError(
            'Unlock a profile before saving notification settings.');
      }
      final time = '${_summaryTime.hour.toString().padLeft(2, '0')}:'
          '${_summaryTime.minute.toString().padLeft(2, '0')}';
      final repository = RecurringRepository(ProfileId(profileId), database);
      await repository.updateNotificationPreferences(
        enabled: _enabled,
        leadMinutes: _leadMinutes,
        dailySummaryEnabled: _dailySummaryEnabled,
        dailySummaryTime: time,
        budgetWarningPercent: _budgetWarningPercent,
        budgetLimitPercent: _budgetLimitPercent,
      );

      final runtime = scope.notificationRuntime;
      var permission = await runtime.hasNotificationPermission();
      if (_enabled && !permission) {
        permission = await runtime.requestPermission();
      }
      if (runtime.activeProfileId != profileId) {
        await runtime.activateProfile(profileId);
      } else {
        await runtime.refreshActiveProfile();
      }
      if (!mounted) return;
      setState(() {
        _permission = permission;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(!_enabled
              ? 'Settings saved. Reminder notifications are off.'
              : !permission
                  ? 'Settings saved, but device permission is not granted.'
                  : 'Settings saved. Scheduling status is available in notification history.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save notification settings: $error';
      });
    }
  }

  Future<void> _requestPermission() async {
    try {
      final runtime = ProfileAccessScope.of(context).notificationRuntime;
      await runtime.requestPermission();
      final currentPermission = await runtime.hasNotificationPermission();
      if (!mounted) return;
      setState(() => _permission = currentPermission);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(currentPermission
                ? 'Notification permission granted.'
                : 'Notification permission was not granted.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(context.tr('Could not request notification permission.'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Notification settings'))),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Card(
                    color: colors.errorContainer,
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(_error!),
                    ),
                  ),
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr('Device permission'),
                            style: Theme.of(context).textTheme.titleMedium),
                        SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              _permission == true
                                  ? Icons.check_circle_outline
                                  : Icons.notifications_off_outlined,
                              color: _permission == true
                                  ? colors.primary
                                  : colors.error,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(_permission == true
                                  ? 'Notifications are allowed on this device.'
                                  : 'Notifications are not currently allowed.'),
                            ),
                          ],
                        ),
                        if (_permission != true)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _requestPermission,
                              icon: Icon(Icons.notifications_active_outlined),
                              label: Text(context.tr('Request permission')),
                            ),
                          ),
                        Text(
                          context.tr(
                              'Device permission and profile notification settings are separate. Exact delivery time is not guaranteed.'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Ledger due-date reminders use the same reminder switch and lead-time setting. Only entries with a due date and an outstanding balance are scheduled. Notification text is generic and does not show party names or amounts on the lock screen.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(context.tr('Recurring reminders')),
                          subtitle: Text(context.tr(
                              'Allow notifications for active recurring rules.')),
                          value: _enabled,
                          onChanged: (value) =>
                              setState(() => _enabled = value),
                        ),
                        SizedBox(height: 8),
                        DropdownButtonFormField<int>(
                          value: _leadMinutes,
                          decoration: InputDecoration(
                              labelText: 'Notify before due time'),
                          items: [
                            DropdownMenuItem(
                                value: 0,
                                child: Text(context.tr('At due time'))),
                            DropdownMenuItem(
                                value: 5,
                                child: Text(context.tr('5 minutes before'))),
                            DropdownMenuItem(
                                value: 10,
                                child: Text(context.tr('10 minutes before'))),
                            DropdownMenuItem(
                                value: 15,
                                child: Text(context.tr('15 minutes before'))),
                            DropdownMenuItem(
                                value: 30,
                                child: Text(context.tr('30 minutes before'))),
                            DropdownMenuItem(
                                value: 60,
                                child: Text(context.tr('1 hour before'))),
                            DropdownMenuItem(
                                value: 1440,
                                child: Text(context.tr('1 day before'))),
                          ],
                          onChanged: _enabled
                              ? (value) {
                                  if (value != null) {
                                    setState(() => _leadMinutes = value);
                                  }
                                }
                              : null,
                        ),
                        Divider(height: 28),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            context.tr('Budget threshold alerts'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        SizedBox(height: 8),
                        DropdownButtonFormField<int>(
                          value: _budgetWarningPercent,
                          decoration: InputDecoration(
                            labelText: context.tr('Warning alert at'),
                            helperText: context.tr(
                                'First alert when spending reaches this percentage.'),
                          ),
                          items: [
                            for (final value in [50, 60, 70, 75, 80, 85, 90, 95]
                                .where((value) => value < _budgetLimitPercent))
                              DropdownMenuItem(
                                value: value,
                                child: Text('$value%'),
                              ),
                          ],
                          onChanged: _enabled
                              ? (value) {
                                  if (value != null) {
                                    setState(
                                        () => _budgetWarningPercent = value);
                                  }
                                }
                              : null,
                        ),
                        SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                          value: _budgetLimitPercent,
                          decoration: InputDecoration(
                            labelText: context.tr('Limit alert at'),
                            helperText: context.tr(
                                'Second alert when spending reaches this percentage.'),
                          ),
                          items: [
                            for (final value in [
                              80,
                              85,
                              90,
                              95,
                              100
                            ].where((value) => value > _budgetWarningPercent))
                              DropdownMenuItem(
                                value: value,
                                child: Text('$value%'),
                              ),
                          ],
                          onChanged: _enabled
                              ? (value) {
                                  if (value != null) {
                                    setState(() => _budgetLimitPercent = value);
                                  }
                                }
                              : null,
                        ),
                        SizedBox(height: 8),
                        Text(
                          context.tr(
                              'The warning percentage must be lower than the limit percentage. Alerts are generated only from saved expenses.'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Divider(height: 28),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(context.tr('Daily reminder summary')),
                          subtitle: Text(context.tr(
                              'A generic summary of due and overdue reminders.')),
                          value: _dailySummaryEnabled,
                          onChanged: (value) =>
                              setState(() => _dailySummaryEnabled = value),
                        ),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(context.tr('Summary time')),
                          subtitle: Text(_summaryTime.format(context)),
                          trailing: Icon(Icons.access_time),
                          enabled: _dailySummaryEnabled,
                          onTap: _dailySummaryEnabled
                              ? () async {
                                  final selected = await showTimePicker(
                                    context: context,
                                    initialTime: _summaryTime,
                                  );
                                  if (selected != null && mounted) {
                                    setState(() => _summaryTime = selected);
                                  }
                                }
                              : null,
                        ),
                        SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            icon: _saving
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : Icon(Icons.save_outlined),
                            label:
                                Text(_saving ? 'Saving...' : 'Save settings'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 12),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(Icons.history),
                        title: Text(context.tr('Notification history')),
                        subtitle: Text(context.tr(
                            'Review saved schedule and reconciliation operations.')),
                        trailing: Icon(Icons.chevron_right),
                        onTap: () => context.push('/notifications/diagnostics'),
                      ),
                      Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.repeat),
                        title: Text(context.tr('Recurring rules')),
                        subtitle: Text(context
                            .tr('Manage due dates and active reminders.')),
                        trailing: Icon(Icons.chevron_right),
                        onTap: () => context.push('/recurring'),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  context.tr(
                      'These settings are stored in the currently unlocked encrypted profile. Saved history records scheduling operations, not proof that the operating system displayed a notification.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
    );
  }
}
