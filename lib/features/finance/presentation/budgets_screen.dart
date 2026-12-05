import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/preferences/date_format_preferences.dart';
import '../../../core/profiles/profile_id.dart';
import '../data/finance_repositories.dart';

class BudgetsScreen extends StatefulWidget {
  BudgetsScreen({super.key});
  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, Object?>> _budgets = [];
  List<Map<String, Object?>> _categories = [];
  List<String> _currencies = ['INR'];
  String _datePattern = DateFormatPreferences.defaultPattern;
  final Map<String, int> _spent = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _load();
  }

  Future<void> _load() async {
    try {
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (pid == null || db == null)
        throw StateError('Unlock a profile to manage budgets.');
      final repo = BudgetRepository(pid, db);
      final datePattern = await DateFormatPreferences.load();
      final budgets = await repo.list(includeArchived: true);
      final categories = await CategoryRepository(pid, db).list('expense');
      final accounts = await AccountRepository(pid, db).list();
      final currencies = accounts
          .map((account) => account['currency_code'] as String? ?? 'INR')
          .toSet()
          .toList()
        ..sort();
      if (currencies.isEmpty) currencies.add('INR');
      final spent = <String, int>{};
      for (final b in budgets) {
        spent[b['id'] as String] = await repo.spentMinor(b);
      }
      if (!mounted) return;
      setState(() {
        _budgets = budgets;
        _categories = categories;
        _currencies = currencies;
        _datePattern = datePattern;
        _spent
          ..clear()
          ..addAll(spent);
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
      // Budget changes remain saved if notification reconciliation is unavailable.
    }
  }

  int? _parseMinor(String raw) {
    final v = raw.trim().replaceAll(',', '');
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(v)) return null;
    final p = v.split('.');
    final whole = int.tryParse(p[0]);
    if (whole == null || whole > (1 << 52)) return null;
    return whole * 100 + (p.length == 1 ? 0 : int.parse(p[1].padRight(2, '0')));
  }

  DateTime _startFor(String period, DateTime now) {
    if (period == 'weekly') {
      final day = DateTime(now.year, now.month, now.day);
      return day.subtract(Duration(days: day.weekday - DateTime.monday));
    }
    if (period == 'yearly') return DateTime(now.year);
    return DateTime(now.year, now.month);
  }

  DateTime _next(DateTime start, String period) {
    if (period == 'weekly') return start.add(Duration(days: 7));
    if (period == 'yearly') return DateTime(start.year + 1);
    return DateTime(start.year, start.month + 1);
  }

  String _utc(DateTime local) => local.toUtc().toIso8601String();

  Future<void> _create() async {
    final name = TextEditingController();
    final amount = TextEditingController();
    String period = 'monthly';
    String? categoryId;
    String currencyCode =
        _currencies.contains('INR') ? 'INR' : _currencies.first;
    final now = DateTime.now();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                  title: Text(context.tr('Create budget')),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: name,
                        autofocus: true,
                        decoration: InputDecoration(labelText: 'Budget name')),
                    SizedBox(height: 10),
                    TextField(
                        controller: amount,
                        keyboardType:
                            TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                            labelText: 'Limit ($currencyCode)')),
                    SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: currencyCode,
                      decoration:
                          InputDecoration(labelText: context.tr('Currency')),
                      items: [
                        for (final code in _currencies)
                          DropdownMenuItem(value: code, child: Text(code)),
                      ],
                      onChanged: (value) {
                        if (value != null) update(() => currencyCode = value);
                      },
                    ),
                    SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                        value: period,
                        decoration: InputDecoration(labelText: 'Period'),
                        items: [
                          DropdownMenuItem(
                              value: 'weekly',
                              child: Text(context.tr('Weekly'))),
                          DropdownMenuItem(
                              value: 'monthly',
                              child: Text(context.tr('Monthly'))),
                          DropdownMenuItem(
                              value: 'yearly',
                              child: Text(context.tr('Yearly'))),
                        ],
                        onChanged: (v) {
                          if (v != null) update(() => period = v);
                        }),
                    SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                        value: categoryId,
                        decoration: InputDecoration(
                            labelText:
                                'Category (optional, all expenses if blank)'),
                        items: [
                          DropdownMenuItem<String?>(
                              value: null,
                              child: Text(context.tr('All expenses'))),
                          for (final c in _categories)
                            DropdownMenuItem<String?>(
                                value: c['id'] as String,
                                child: Text(c['name'] as String)),
                        ],
                        onChanged: (v) => update(() => categoryId = v)),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(context.tr('Cancel'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(context.tr('Create'))),
                  ],
                )));
    if (ok == true && mounted) {
      final minor = _parseMinor(amount.text);
      if (name.text.trim().isEmpty || minor == null || minor <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context
                .tr('Enter a name and a valid positive budget limit.'))));
      } else {
        try {
          final start = _startFor(period, now);
          final end = _next(start, period);
          final scope = ProfileAccessScope.of(context);
          await BudgetRepository(scope.databaseSession.activeProfileId!,
                  scope.databaseSession.activeDatabaseHandle!)
              .create(
            id: ProfileId.generate().value,
            name: name.text.trim(),
            periodType: period,
            periodStart: _utc(start),
            periodEnd: _utc(end),
            amountMinor: minor,
            currencyCode: currencyCode,
            categoryId: categoryId,
          );
          await _refresh();
        } catch (e) {
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not create budget: $e')));
        }
      }
    }
    name.dispose();
    amount.dispose();
  }

  Future<void> _edit(Map<String, Object?> budget) async {
    final name = TextEditingController(text: budget['name'] as String);
    final amount = TextEditingController(
      text: ((budget['amount_minor'] as num).toInt() / 100).toStringAsFixed(2),
    );
    String? categoryId = budget['category_id'] as String?;
    String currencyCode = (budget['currency_code'] as String?) ?? 'INR';
    if (!_currencies.contains(currencyCode)) _currencies.add(currencyCode);
    final validCategoryIds = _categories.map((c) => c['id'] as String).toSet();
    if (categoryId != null && !validCategoryIds.contains(categoryId)) {
      categoryId = null;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(context.tr('Edit budget')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: InputDecoration(labelText: 'Budget name'),
                ),
                SizedBox(height: 10),
                TextField(
                  controller: amount,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration:
                      InputDecoration(labelText: 'Limit ($currencyCode)'),
                ),
                SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: currencyCode,
                  decoration:
                      InputDecoration(labelText: context.tr('Currency')),
                  items: [
                    for (final code in _currencies)
                      DropdownMenuItem(value: code, child: Text(code)),
                  ],
                  onChanged: (value) {
                    if (value != null) update(() => currencyCode = value);
                  },
                ),
                SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  value: categoryId,
                  decoration: InputDecoration(labelText: 'Category'),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(context.tr('All expenses')),
                    ),
                    for (final c in _categories)
                      DropdownMenuItem<String?>(
                        value: c['id'] as String,
                        child: Text(c['name'] as String),
                      ),
                  ],
                  onChanged: (value) => update(() => categoryId = value),
                ),
                SizedBox(height: 8),
                Text(
                  context.tr(
                      'The existing budget period and its dates will remain unchanged.'),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.tr('Save changes')),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      final minor = _parseMinor(amount.text);
      if (name.text.trim().isEmpty || minor == null || minor <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context
                  .tr('Enter a name and a valid positive budget limit.'))),
        );
      } else {
        try {
          final scope = ProfileAccessScope.of(context);
          await BudgetRepository(
            scope.databaseSession.activeProfileId!,
            scope.databaseSession.activeDatabaseHandle!,
          ).updateDetails(
            id: budget['id'] as String,
            name: name.text,
            amountMinor: minor,
            currencyCode: currencyCode,
            categoryId: categoryId,
          );
          await _refresh();
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Could not update budget: $e')),
            );
          }
        }
      }
    }
    name.dispose();
    amount.dispose();
  }

  Future<void> _restore(Map<String, Object?> budget) async {
    try {
      final scope = ProfileAccessScope.of(context);
      await BudgetRepository(
        scope.databaseSession.activeProfileId!,
        scope.databaseSession.activeDatabaseHandle!,
      ).setArchived(budget['id'] as String, false);
      await _refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not restore budget: $e')),
        );
      }
    }
  }

  Future<void> _archive(Map<String, Object?> budget) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(context.tr('Archive budget?')),
              content: Text(context.tr(
                  'Archived budgets are hidden from the active budget list.')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(context.tr('Cancel'))),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(context.tr('Archive'))),
              ],
            ));
    if (yes == true && mounted) {
      try {
        final scope = ProfileAccessScope.of(context);
        await BudgetRepository(scope.databaseSession.activeProfileId!,
                scope.databaseSession.activeDatabaseHandle!)
            .archive(budget['id'] as String);
        await _refresh();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Archive failed: $e')));
      }
    }
  }

  String _money(int n, [String currency = 'INR']) {
    final symbol = currency == 'INR' ? '₹' : '$currency ';
    final absolute = n.abs();
    return '${n < 0 ? '−' : ''}$symbol${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final active = _budgets.where((b) => b['is_archived'] != 1).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Budgets')), actions: [
        IconButton(onPressed: _refresh, icon: Icon(Icons.refresh)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _create,
          icon: Icon(Icons.add),
          label: Text(context.tr('Create budget'))),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center)))
              : _budgets.isEmpty
                  ? Center(
                      child: Text(context
                          .tr('No budgets yet. Create your first budget.')))
                  : ListView(
                      padding: EdgeInsets.fromLTRB(12, 12, 12, 96),
                      children: [
                          if (active.isEmpty)
                            Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(context.tr(
                                  'No active budgets. Archived budgets are listed below.')),
                            ),
                          for (final b in active)
                            Builder(builder: (context) {
                              final id = b['id'] as String;
                              final limit = (b['amount_minor'] as num).toInt();
                              final spent = _spent[id] ?? 0;
                              final ratio = limit == 0 ? 0.0 : spent / limit;
                              final currencyCode =
                                  (b['currency_code'] as String?) ?? 'INR';
                              final progress = ratio.clamp(0.0, 1.0);
                              final over = spent > limit;
                              final approaching = !over &&
                                  limit > 0 &&
                                  spent >= limit - (limit ~/ 5);
                              final statusLabel = over
                                  ? context.tr('Over budget')
                                  : approaching
                                      ? context.tr('Approaching budget (80%+)')
                                      : context.tr('Within budget');
                              final matchingCategories = _categories
                                  .where((c) => c['id'] == b['category_id'])
                                  .toList();
                              final cat = matchingCategories.isEmpty
                                  ? null
                                  : matchingCategories.first;
                              final start =
                                  DateTime.tryParse(b['period_start'] as String)
                                      ?.toLocal();
                              final end =
                                  DateTime.tryParse(b['period_end'] as String)
                                      ?.toLocal();
                              return Card(
                                  child: Padding(
                                      padding: EdgeInsets.all(16),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(children: [
                                              Expanded(
                                                  child: Text(
                                                      b['name'] as String,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .titleMedium
                                                          ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700))),
                                              PopupMenuButton<String>(
                                                onSelected: (v) {
                                                  if (v == 'edit') _edit(b);
                                                  if (v == 'archive')
                                                    _archive(b);
                                                },
                                                itemBuilder: (_) => [
                                                  PopupMenuItem(
                                                      value: 'edit',
                                                      child: Text(
                                                          context.tr('Edit'))),
                                                  PopupMenuItem(
                                                      value: 'archive',
                                                      child: Text(context
                                                          .tr('Archive'))),
                                                ],
                                              ),
                                            ]),
                                            Text(
                                                '${(b['period_type'] as String).toUpperCase()} • $currencyCode • ${cat?['name'] ?? 'All expense categories'}'),
                                            if (start != null && end != null)
                                              Text(
                                                '${DateFormatPreferences.format(start, _datePattern)} to '
                                                '${DateFormatPreferences.format(end.subtract(Duration(days: 1)), _datePattern)}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                            SizedBox(height: 14),
                                            Row(children: [
                                              Expanded(
                                                  child: Text(
                                                      'Spent ${_money(spent, currencyCode)}',
                                                      style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: over
                                                              ? Theme.of(
                                                                      context)
                                                                  .colorScheme
                                                                  .error
                                                              : null))),
                                              Text(
                                                  'Limit ${_money(limit, currencyCode)}'),
                                            ]),
                                            SizedBox(height: 8),
                                            TweenAnimationBuilder<double>(
                                              tween: Tween(
                                                  begin: 0, end: progress),
                                              duration:
                                                  Duration(milliseconds: 500),
                                              builder: (context, value, _) =>
                                                  LinearProgressIndicator(
                                                value: value,
                                                minHeight: 9,
                                                color: over
                                                    ? Theme.of(context)
                                                        .colorScheme
                                                        .error
                                                    : approaching
                                                        ? Theme.of(context)
                                                            .colorScheme
                                                            .tertiary
                                                        : null,
                                              ),
                                            ),
                                            SizedBox(height: 6),
                                            Text(
                                              '$statusLabel • ${over ? 'Over budget by ${_money(spent - limit)}' : '${_money(limit - spent)} remaining'}',
                                              style: TextStyle(
                                                color: over
                                                    ? Theme.of(context)
                                                        .colorScheme
                                                        .error
                                                    : approaching
                                                        ? Theme.of(context)
                                                            .colorScheme
                                                            .tertiary
                                                        : null,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ])));
                            }),
                          if (_budgets.any((b) => b['is_archived'] == 1)) ...[
                            Padding(
                              padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
                              child: Text(
                                context.tr('Budget history'),
                                style: TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w700),
                              ),
                            ),
                            for (final b
                                in _budgets.where((b) => b['is_archived'] == 1))
                              Card(
                                child: ListTile(
                                  title: Text(b['name'] as String),
                                  subtitle: Text(
                                    'Archived • ${b['period_type']} • ₹${((b['amount_minor'] as num).toInt() / 100).toStringAsFixed(2)}',
                                  ),
                                  trailing: TextButton(
                                    onPressed: () => _restore(b),
                                    child: Text(context.tr('Restore')),
                                  ),
                                ),
                              ),
                          ],
                        ]),
    );
  }
}
