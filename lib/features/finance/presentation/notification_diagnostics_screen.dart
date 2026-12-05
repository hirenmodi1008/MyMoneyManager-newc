import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/preferences/date_format_preferences.dart';
import '../notifications/notification_diagnostics.dart';
import '../notifications/notification_runtime.dart';

class NotificationDiagnosticsScreen extends StatefulWidget {
  const NotificationDiagnosticsScreen({super.key});

  @override
  State<NotificationDiagnosticsScreen> createState() =>
      _NotificationDiagnosticsScreenState();
}

class _NotificationDiagnosticsScreenState
    extends State<NotificationDiagnosticsScreen> {
  bool _loading = true;
  String _datePattern = DateFormatPreferences.defaultPattern;
  bool? _permission;
  String? _error;
  bool _historyLoading = false;
  String? _historyError;
  List<Map<String, Object?>> _persistentEvents = const [];
  List<NotificationPendingStatus> _pendingItems = const [];
  bool _pendingLoading = false;

  NotificationDiagnostics get _diagnostics =>
      ProfileAccessScope.of(context).notificationRuntime.diagnostics;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final datePattern = await DateFormatPreferences.load();
      if (!mounted) return;
      setState(() => _datePattern = datePattern);
      final allowed = await ProfileAccessScope.of(context)
          .notificationRuntime
          .hasNotificationPermission();
      if (!mounted) return;
      setState(() {
        _permission = allowed;
        _loading = false;
      });
      await _refreshPendingSchedule();
      await _refreshPersistentHistory();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _permission = null;
        _error = 'Notification permission status could not be checked.';
        _loading = false;
      });
    }
  }

  Future<void> _refreshPendingSchedule() async {
    if (!mounted) return;
    setState(() => _pendingLoading = true);
    try {
      final items = await ProfileAccessScope.of(context)
          .notificationRuntime
          .inspectPendingSchedule();
      if (!mounted) return;
      setState(() {
        _pendingItems = items;
        _pendingLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pendingItems = const [];
        _pendingLoading = false;
      });
    }
  }

  String _notificationKindLabel(String kind) => switch (kind) {
        'budget_threshold' => 'Budget threshold alert',
        'ledger_due' => 'Ledger due reminder',
        'daily_summary' => 'Daily reminder summary',
        'backup_reminder' => 'Backup reminder',
        _ => 'Recurring reminder',
      };

  Future<void> _refreshPersistentHistory() async {
    final scope = ProfileAccessScope.of(context);
    final profileId = scope.databaseSession.activeProfileId?.value;
    final database = scope.databaseSession.activeDatabaseHandle;
    if (profileId == null || database == null) {
      if (!mounted) return;
      setState(() {
        _persistentEvents = const [];
        _historyError =
            'Unlock a profile to view its saved notification history.';
        _historyLoading = false;
      });
      return;
    }
    setState(() {
      _historyLoading = true;
      _historyError = null;
    });
    try {
      final rows = await database.query(
        'notification_operation_log',
        orderBy: 'id DESC',
        limit: 100,
      );
      if (!mounted) return;
      setState(() {
        _persistentEvents = rows;
        _historyLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _historyError =
            'Saved notification history is not available for this profile.';
        _historyLoading = false;
      });
    }
  }

  Future<void> _requestPermission() async {
    try {
      final granted = await ProfileAccessScope.of(context)
          .notificationRuntime
          .requestPermission();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(granted
              ? 'Notification permission granted.'
              : 'Notification permission was not granted.'),
        ),
      );
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Could not request notification permission.')),
      );
    }
  }

  String _time(DateTime value) {
    final local = value.toLocal();
    final date = DateFormat(_datePattern).format(local);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(local));
    return '$date, $time';
  }

  String _operationLabel(String value) => switch (value) {
        'reconcile' => 'Reconciliation',
        'permission_check' => 'Permission check',
        'schedule' => 'Schedule notification',
        'cancel' => 'Cancel notification',
        'verify' => 'Verify scheduled state',
        'journal' => 'Save operation history',
        _ => 'Notification operation',
      };

  String _outcomeLabel(String operation, String value) {
    if (value == 'success') {
      return switch (operation) {
        'schedule' => 'Plugin accepted schedule request',
        'cancel' => 'Plugin accepted cancellation request',
        'verify' => 'OS pending list verified',
        'reconcile' => 'Reconciliation completed',
        _ => 'Completed',
      };
    }
    return switch (value) {
      'started' => 'Started',
      'denied' => 'Permission denied',
      'failed' => 'Failed',
      'skipped' => 'Skipped',
      _ => 'Unknown',
    };
  }

  @override
  Widget build(BuildContext context) {
    final events = _diagnostics.events.reversed.toList(growable: false);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification diagnostics'),
        actions: [
          IconButton(
            tooltip: 'Refresh permission status',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Device permission',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (_loading)
                    const LinearProgressIndicator()
                  else if (_error != null)
                    Text(_error!)
                  else
                    Row(
                      children: [
                        Icon(
                          _permission == true
                              ? Icons.check_circle_outline
                              : Icons.notifications_off_outlined,
                          color: _permission == true
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_permission == true
                              ? 'Notifications are allowed by the device.'
                              : 'Notifications are not currently allowed.'),
                        ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _loading ? null : _refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Check again'),
                      ),
                      FilledButton.icon(
                        onPressed: _loading || _permission == true
                            ? null
                            : _requestPermission,
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: const Text('Request permission'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Permission status comes from Android/iOS. Allowing permission does not guarantee exact delivery time.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text('Current OS pending status',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              IconButton(
                tooltip: 'Refresh pending status',
                onPressed: _pendingLoading ? null : _refreshPendingSchedule,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (_pendingLoading)
            const LinearProgressIndicator()
          else if (_pendingItems.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'No intended notifications are currently listed for this profile.'),
              ),
            )
          else
            ..._pendingItems.map((item) => Card(
                  child: ListTile(
                    leading: Icon(
                      item.isPending
                          ? Icons.schedule_outlined
                          : Icons.help_outline,
                    ),
                    title: Text(_notificationKindLabel(item.kind)),
                    subtitle: Text(
                      item.scheduledAt == null
                          ? (item.isPending
                              ? 'Pending with operating system'
                              : 'Not in operating-system pending list')
                          : '${item.isPending ? 'Pending with operating system' : 'Not in operating-system pending list'} • ${_time(item.scheduledAt!)}',
                    ),
                    trailing: Icon(
                      item.isPending
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                    ),
                  ),
                )),
          Text(
            'Pending means the OS currently lists the request. Not pending does not tell us whether it was delivered, dismissed, expired, or removed.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text('Recent activity',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              TextButton.icon(
                onPressed:
                    events.isEmpty ? null : () => setState(_diagnostics.clear),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Clear'),
              ),
            ],
          ),
          if (events.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'No diagnostic activity has been recorded in this app session yet.',
                ),
              ),
            )
          else
            ...events.map(
              (event) => Card(
                child: ListTile(
                  leading: Icon(
                    event.outcome == 'failed' || event.outcome == 'denied'
                        ? Icons.warning_amber_outlined
                        : Icons.notifications_none,
                  ),
                  title: Text(_operationLabel(event.operation)),
                  subtitle: Text(
                    '${_outcomeLabel(event.operation, event.outcome)} • ${_time(event.occurredAt)}',
                  ),
                  trailing:
                      event.itemCount > 0 ? Text('${event.itemCount}') : null,
                ),
              ),
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text('Saved notification history',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              IconButton(
                tooltip: 'Refresh saved history',
                onPressed: _historyLoading ? null : _refreshPersistentHistory,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (_historyLoading)
            const LinearProgressIndicator()
          else if (_historyError != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_historyError!),
              ),
            )
          else if (_persistentEvents.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'No saved notification operations for this profile yet.'),
              ),
            )
          else
            ..._persistentEvents.map((event) {
              final outcome = event['outcome']?.toString() ?? 'unknown';
              final operation = event['operation']?.toString() ?? 'unknown';
              final occurredAt = DateTime.tryParse(
                event['occurred_at']?.toString() ?? '',
              );
              final count = (event['item_count'] as num?)?.toInt() ?? 0;
              return Card(
                child: ListTile(
                  leading: Icon(
                    outcome == 'failed' || outcome == 'denied'
                        ? Icons.warning_amber_outlined
                        : Icons.history,
                  ),
                  title: Text(_operationLabel(operation)),
                  subtitle: Text(
                    '${_outcomeLabel(operation, outcome)}'
                    '${occurredAt == null ? '' : ' • ${_time(occurredAt)}'}',
                  ),
                  trailing: count > 0 ? Text('$count') : null,
                ),
              );
            }),
          const SizedBox(height: 12),
          Text(
            'Saved history is stored inside the active encrypted profile database. It records operation outcomes, not proof that the operating system displayed a notification.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Text(
            'Privacy: in-memory diagnostics are cleared when the app process ends. Saved history contains only operation, outcome, UTC timestamp, and item count. It excludes profile IDs, transaction details, account names, notification content, and error messages.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
