import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import 'package:go_router/go_router.dart';
import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/profiles/profile_id.dart';
import '../data/recurring_repository.dart';
import 'package:intl/intl.dart';
import '../../../core/preferences/date_format_preferences.dart';

class RecurringScreen extends StatefulWidget {
  RecurringScreen({super.key});
  @override
  State<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends State<RecurringScreen> {
  bool _loading = true;
  String _datePattern = DateFormatPreferences.defaultPattern;
  String? _error;
  RecurringRepository? _repo;
  List<Map<String, Object?>> _rules = [];
  List<Map<String, Object?>> _accounts = [];
  List<Map<String, Object?>> _incomeCategories = [];
  List<Map<String, Object?>> _expenseCategories = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _load();
  }

  Future<void> _load() async {
    try {
      _datePattern = await DateFormatPreferences.load();
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (pid == null || db == null)
        throw StateError('Select and unlock a profile first.');
      final repo = RecurringRepository(pid, db);
      final rules = await repo.list();
      final accounts = await db.query('accounts',
          where: 'is_archived = ?', whereArgs: [0], orderBy: 'name');
      final incomeCategories = await db.query(
        'categories',
        where: 'kind = ? AND is_archived = ?',
        whereArgs: ['income', 0],
        orderBy: 'name',
      );
      final expenseCategories = await db.query(
        'categories',
        where: 'kind = ? AND is_archived = ?',
        whereArgs: ['expense', 0],
        orderBy: 'name',
      );
      if (!mounted) return;
      setState(() {
        _repo = repo;
        _rules = rules;
        _accounts = accounts;
        _incomeCategories = incomeCategories;
        _expenseCategories = expenseCategories;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = e.toString();
        });
    }
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    await _load();
    if (!mounted) return;
    try {
      await ProfileAccessScope.of(context)
          .notificationRuntime
          .refreshActiveProfile();
    } catch (_) {
      // Database edits remain saved even when native notification services
      // are not configured or permission has not been granted.
    }
  }

  String _money(Object? value, Object? currency) {
    final minor = (value as num?)?.toInt() ?? 0;
    final code = currency?.toString() ?? 'INR';
    return '$code ${(minor ~/ 100)}.${(minor % 100).abs().toString().padLeft(2, '0')}';
  }

  String _currencyForAccount(String accountId) {
    final account = _accounts.firstWhere((a) => a['id'] == accountId);
    return account['currency_code'] as String? ?? 'INR';
  }

  String _accountName(Object? id) {
    for (final account in _accounts) {
      if (account['id'] == id) return account['name'] as String;
    }
    return 'Account';
  }

  String _frequency(String value) => switch (value) {
        'daily' => 'Daily',
        'weekly' => 'Weekly',
        'monthly' => 'Monthly',
        'yearly' => 'Yearly',
        _ => value,
      };

  Future<DateTime?> _pickLocalDateTime(
    DateTime initial, {
    required BuildContext pickerContext,
  }) async {
    final date = await showDatePicker(
      context: pickerContext,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: pickerContext,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  String _formatDueDateTime(DateTime value) {
    final date = DateFormat(_datePattern).format(value);
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(value),
    );
    return '$date • $time';
  }

  Future<void> _addRule() async {
    if (_accounts.isEmpty) {
      _message('Create an account before adding a recurring rule.');
      return;
    }
    final title = TextEditingController();
    final amount = TextEditingController();
    String kind = 'expense';
    String frequency = 'monthly';
    String accountId = _accounts.first['id'] as String;
    String? destinationAccountId;
    String? categoryId;
    DateTime due = DateTime.now();
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => AlertDialog(
          title: Text(context.tr('New recurring reminder')),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                      controller: title,
                      decoration: InputDecoration(labelText: 'Title'),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter a title'
                          : null),
                  TextFormField(
                    controller: amount,
                    keyboardType:
                        TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                        labelText:
                            'Amount (${_currencyForAccount(accountId)})'),
                    validator: (v) {
                      final parsed =
                          double.tryParse((v ?? '').replaceAll(',', ''));
                      return parsed == null || parsed <= 0
                          ? 'Enter a valid amount'
                          : null;
                    },
                  ),
                  DropdownButtonFormField<String>(
                    value: kind,
                    decoration: InputDecoration(labelText: 'Type'),
                    items: [
                      DropdownMenuItem(
                          value: 'income', child: Text(context.tr('Income'))),
                      DropdownMenuItem(
                          value: 'expense', child: Text(context.tr('Expense'))),
                      DropdownMenuItem(
                          value: 'transfer',
                          child: Text(context.tr('Transfer reminder')))
                    ],
                    onChanged: (v) {
                      if (v != null)
                        update(() {
                          kind = v;
                          categoryId = null;
                          destinationAccountId = null;
                        });
                    },
                  ),
                  DropdownButtonFormField<String>(
                    value: frequency,
                    decoration: InputDecoration(labelText: 'Frequency'),
                    items: [
                      DropdownMenuItem(
                          value: 'daily', child: Text(context.tr('Daily'))),
                      DropdownMenuItem(
                          value: 'weekly', child: Text(context.tr('Weekly'))),
                      DropdownMenuItem(
                          value: 'monthly', child: Text(context.tr('Monthly'))),
                      DropdownMenuItem(
                          value: 'yearly', child: Text(context.tr('Yearly')))
                    ],
                    onChanged: (v) {
                      if (v != null) update(() => frequency = v);
                    },
                  ),
                  DropdownButtonFormField<String>(
                    value: accountId,
                    decoration: InputDecoration(labelText: 'Account'),
                    items: _accounts
                        .map((a) => DropdownMenuItem(
                            value: a['id'] as String,
                            child: Text(a['name'] as String)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null)
                        update(() {
                          accountId = v;
                          if (destinationAccountId == v)
                            destinationAccountId = null;
                        });
                    },
                  ),
                  if (kind == 'transfer') ...[
                    SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: destinationAccountId,
                      decoration:
                          InputDecoration(labelText: 'Destination account'),
                      items: _accounts
                          .where((a) =>
                              a['id'] != accountId &&
                              a['currency_code'] ==
                                  _accounts.firstWhere((x) =>
                                      x['id'] == accountId)['currency_code'])
                          .map((a) => DropdownMenuItem(
                                value: a['id'] as String,
                                child: Text(a['name'] as String),
                              ))
                          .toList(),
                      onChanged: (v) => update(() => destinationAccountId = v),
                      validator: (v) =>
                          v == null ? 'Choose a destination account' : null,
                    ),
                  ] else ...[
                    SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: categoryId,
                      decoration: InputDecoration(labelText: 'Category'),
                      items: (kind == 'income'
                              ? _incomeCategories
                              : _expenseCategories)
                          .map((c) => DropdownMenuItem(
                                value: c['id'] as String,
                                child: Text(c['name'] as String),
                              ))
                          .toList(),
                      onChanged: (v) => update(() => categoryId = v),
                      validator: (v) => v == null ? 'Choose a category' : null,
                    ),
                  ],
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('First reminder date and time')),
                    subtitle: Text(_formatDueDateTime(due)),
                    trailing: Icon(Icons.calendar_month),
                    onTap: () async {
                      final picked = await _pickLocalDateTime(
                        due,
                        pickerContext: dialogContext,
                      );
                      if (picked != null) update(() => due = picked);
                    },
                  ),
                  Text(
                      context.tr(
                          'This creates a reminder only. It will never post a transaction automatically.'),
                      style: TextStyle(fontSize: 12)),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(context.tr('Cancel'))),
            FilledButton(
                onPressed: () {
                  if (formKey.currentState!.validate())
                    Navigator.pop(dialogContext, true);
                },
                child: Text(context.tr('Save'))),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      try {
        final minor =
            (double.parse(amount.text.replaceAll(',', '')) * 100).round();
        final selectedAccount =
            _accounts.firstWhere((a) => a['id'] == accountId);
        await _repo!.create(
          id: ProfileId.generate().value,
          title: title.text,
          kind: kind,
          amountMinor: minor,
          currencyCode: _currencyForAccount(accountId),
          frequency: frequency,
          nextDueAt: due,
          accountId: accountId,
          categoryId: categoryId,
          destinationAccountId: destinationAccountId,
        );
        await _refresh();
      } catch (e) {
        _message(e.toString());
      }
    }
    title.dispose();
    amount.dispose();
  }

  Future<void> _editRule(Map<String, Object?> rule) async {
    final title = TextEditingController(text: rule['title'] as String);
    final amount = TextEditingController(
      text: ((rule['amount_minor'] as num).toInt() / 100).toStringAsFixed(2),
    );
    String frequency = rule['frequency'] as String;
    DateTime due = DateTime.parse(rule['next_due_at'] as String).toLocal();
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => AlertDialog(
          title: Text(context.tr('Edit recurring reminder')),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: title,
                    decoration: InputDecoration(labelText: 'Title'),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Enter a title' : null,
                  ),
                  TextFormField(
                    controller: amount,
                    keyboardType:
                        TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                        labelText: 'Amount (${rule['currency_code']})'),
                    validator: (v) {
                      final value =
                          double.tryParse((v ?? '').replaceAll(',', ''));
                      return value == null || value <= 0
                          ? 'Enter a valid amount'
                          : null;
                    },
                  ),
                  DropdownButtonFormField<String>(
                    value: frequency,
                    decoration: InputDecoration(labelText: 'Frequency'),
                    items: [
                      DropdownMenuItem(
                          value: 'daily', child: Text(context.tr('Daily'))),
                      DropdownMenuItem(
                          value: 'weekly', child: Text(context.tr('Weekly'))),
                      DropdownMenuItem(
                          value: 'monthly', child: Text(context.tr('Monthly'))),
                      DropdownMenuItem(
                          value: 'yearly', child: Text(context.tr('Yearly'))),
                    ],
                    onChanged: (value) {
                      if (value != null) update(() => frequency = value);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('Next due date and time')),
                    subtitle: Text(_formatDueDateTime(due)),
                    trailing: Icon(Icons.calendar_month),
                    onTap: () async {
                      final picked = await _pickLocalDateTime(
                        due,
                        pickerContext: dialogContext,
                      );
                      if (picked != null) update(() => due = picked);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(context.tr('Cancel'))),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate())
                  Navigator.pop(dialogContext, true);
              },
              child: Text(context.tr('Save changes')),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      try {
        final minor =
            (double.parse(amount.text.replaceAll(',', '')) * 100).round();
        await _repo!.updateDetails(
          id: rule['id'] as String,
          title: title.text,
          amountMinor: minor,
          frequency: frequency,
          nextDueAt: due,
        );
        await _refresh();
      } catch (e) {
        _message('Could not update reminder: $e');
      }
    }
    title.dispose();
    amount.dispose();
  }

  Future<void> _changeNextDueDate(Map<String, Object?> rule) async {
    final current = DateTime.parse(rule['next_due_at'] as String).toLocal();
    final picked = await _pickLocalDateTime(
      current,
      pickerContext: context,
    );
    if (picked == null || !mounted) return;
    try {
      await _repo!.updateNextDueAt(rule['id'] as String, picked);
      await _refresh();
    } catch (e) {
      _message('Could not change next due date: $e');
    }
  }

  Future<void> _advanceReminder(Map<String, Object?> rule) async {
    final current = DateTime.parse(rule['next_due_at'] as String).toLocal();
    final frequency = rule['frequency'] as String;
    final next = RecurringRepository.nextOccurrence(current, frequency);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('Advance reminder?')),
        content: Text(
          'Move the next reminder to ${_formatDueDateTime(next)}? '
          'This only updates the reminder. It will not create or record a transaction.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.tr('Advance date'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _repo!.updateNextDueAt(rule['id'] as String, next);
      await _refresh();
    } catch (e) {
      _message('Could not advance reminder: $e');
    }
  }

  DateTime? _dueDate(Map<String, Object?> rule) {
    final raw = rule['next_due_at'];
    if (raw is! String) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  bool _isActive(Map<String, Object?> rule) =>
      (rule['is_active'] as num?)?.toInt() == 1;

  Widget _buildRuleCard(Map<String, Object?> rule) {
    final active = _isActive(rule);
    final due = _dueDate(rule);
    final type = rule['kind'] as String;
    final account = _accountName(rule['account_id']);
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(type == 'income'
              ? Icons.south_west
              : type == 'transfer'
                  ? Icons.swap_horiz
                  : Icons.north_east),
        ),
        title: Text(rule['title'] as String),
        subtitle: Text(
          '${_frequency(rule['frequency'] as String)} • '
          '${due == null ? 'Date unavailable' : _formatDueDateTime(due)}'
          ' • $account${active ? '' : ' • Paused'}',
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'edit') await _editRule(rule);
            if (v == 'date') await _changeNextDueDate(rule);
            if (v == 'advance') await _advanceReminder(rule);
            if (v == 'toggle') {
              await _repo!.setActive(rule['id'] as String, !active);
              await _refresh();
            }
            if (v == 'delete') {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(context.tr('Delete reminder?')),
                  content: Text(
                    context.tr(
                        'This removes the reminder only. No transaction or account balance is changed.'),
                  ),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(context.tr('Cancel'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(context.tr('Delete'))),
                  ],
                ),
              );
              if (confirmed == true) {
                await _repo!.delete(rule['id'] as String);
                await _refresh();
              }
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text(context.tr('Edit'))),
            PopupMenuItem(
                value: 'date', child: Text(context.tr('Change next due date'))),
            PopupMenuItem(
                value: 'advance',
                child: Text(context.tr('Advance to next occurrence'))),
            PopupMenuItem(
                value: 'toggle', child: Text(active ? 'Pause' : 'Resume')),
            PopupMenuItem(value: 'delete', child: Text(context.tr('Delete'))),
          ],
        ),
        isThreeLine: true,
      ),
    );
  }

  Widget _dashboardSection(
    String title,
    IconData icon,
    List<Map<String, Object?>> rules, {
    String? emptyMessage,
  }) {
    if (rules.isEmpty && emptyMessage == null) return SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: Row(
            children: [
              Icon(icon, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              Text('${rules.length}'),
            ],
          ),
        ),
        if (rules.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Text(emptyMessage!),
          )
        else
          ...rules.map(_buildRuleCard),
      ],
    );
  }

  Future<void> _openNotificationPreferences() async {
    await context.push('/notifications/settings');
    if (!mounted) return;
    // Settings can change notification scheduling without changing rule rows.
    // Refresh the list and reconcile from the active profile after returning.
    await _refresh();
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final upcoming = <Map<String, Object?>>[];
    final overdue = <Map<String, Object?>>[];
    final paused = <Map<String, Object?>>[];

    for (final rule in _rules) {
      if (!_isActive(rule)) {
        paused.add(rule);
        continue;
      }
      final due = _dueDate(rule);
      if (due == null || !DateUtils.dateOnly(due).isBefore(today)) {
        upcoming.add(rule);
      } else {
        overdue.add(rule);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Recurring & Reminders')),
        actions: [
          IconButton(
            tooltip: 'Notification preferences',
            onPressed: _openNotificationPreferences,
            icon: Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: 'Notification diagnostics',
            onPressed: () => context.push('/notifications/diagnostics'),
            icon: Icon(Icons.monitor_heart_outlined),
          ),
          IconButton(onPressed: _refresh, icon: Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addRule,
        icon: Icon(Icons.add),
        label: Text(context.tr('Add reminder')),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                      padding: EdgeInsets.all(24), child: Text(_error!)))
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 100),
                    children: [
                      Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.notifications_active_outlined),
                                  SizedBox(width: 12),
                                  Expanded(
                                      child: Text(context.tr(
                                          'Reminders are prompts only. Review and confirm each transaction yourself.'))),
                                ],
                              ),
                              SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                      child: _ReminderCount(
                                          label: 'Upcoming',
                                          count: upcoming.length,
                                          icon:
                                              Icons.event_available_outlined)),
                                  Expanded(
                                      child: _ReminderCount(
                                          label: 'Overdue',
                                          count: overdue.length,
                                          icon: Icons.warning_amber_outlined)),
                                  Expanded(
                                      child: _ReminderCount(
                                          label: 'Paused',
                                          count: paused.length,
                                          icon: Icons.pause_circle_outline)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      _dashboardSection(
                          'Upcoming', Icons.event_available_outlined, upcoming,
                          emptyMessage: 'No upcoming reminders.'),
                      _dashboardSection(
                          'Overdue', Icons.warning_amber_outlined, overdue,
                          emptyMessage: 'No overdue reminders.'),
                      _dashboardSection(
                          'Paused', Icons.pause_circle_outline, paused,
                          emptyMessage: 'No paused reminders.'),
                      if (_rules.isEmpty)
                        Padding(
                          padding: EdgeInsets.only(top: 24),
                          child: Center(
                              child: Text(context.tr(
                                  'No recurring reminders yet. Add one to get started.'))),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _ReminderCount extends StatelessWidget {
  _ReminderCount({
    required this.label,
    required this.count,
    required this.icon,
  });

  final String label;
  final int count;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(icon, color: theme.colorScheme.primary),
        SizedBox(height: 4),
        Text('$count',
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }
}
