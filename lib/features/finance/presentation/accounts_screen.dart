import 'package:flutter/material.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/profiles/profile_id.dart';
import '../../../core/preferences/date_format_preferences.dart';
import '../data/finance_repositories.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, Object?>> _accounts = [];
  final Map<String, AccountBalance> _balances = {};

  int? _parseMinor(String raw) {
    final v = raw.trim().replaceAll(',', '');
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(v)) return null;
    final p = v.split('.');
    final whole = int.tryParse(p[0]);
    if (whole == null || whole > (1 << 52)) return null;
    return whole * 100 + (p.length == 1 ? 0 : int.parse(p[1].padRight(2, '0')));
  }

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
        throw StateError('Unlock a profile to manage accounts.');
      final repo = AccountRepository(pid, db);
      final accounts = await repo.list(includeArchived: true);
      final balances = <String, AccountBalance>{};
      for (final a in accounts) {
        balances[a['id'] as String] = await repo.balance(a['id'] as String);
      }
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _balances
          ..clear()
          ..addAll(balances);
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

  String _money(int minor, String currencyCode) {
    final absolute = minor.abs();
    final whole = absolute ~/ 100;
    final fraction = (absolute % 100).toString().padLeft(2, '0');
    final code =
        RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode) ? currencyCode : 'INR';
    return '${minor < 0 ? '−' : ''}$code $whole.$fraction';
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final opening = TextEditingController(text: '0.00');
    final last4 = TextEditingController();
    final currency = TextEditingController(text: 'INR');
    String type = 'bank';
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                  title: Text(context.tr('Add account')),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: name,
                        autofocus: true,
                        decoration: InputDecoration(
                            labelText: context.tr('Account name'))),
                    const SizedBox(height: 12),
                    TextField(
                        controller: last4,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        decoration: InputDecoration(
                            labelText: context
                                .tr('Bank account last 4 digits (optional)'))),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                        value: type,
                        decoration: InputDecoration(
                            labelText: context.tr('Account type')),
                        items: [
                          DropdownMenuItem(
                              value: 'bank', child: Text(context.tr('Bank'))),
                          DropdownMenuItem(
                              value: 'cash', child: Text(context.tr('Cash'))),
                          DropdownMenuItem(
                              value: 'savings',
                              child: Text(context.tr('Savings'))),
                          DropdownMenuItem(
                              value: 'credit',
                              child: Text(context.tr('Credit'))),
                          DropdownMenuItem(
                              value: 'other',
                              child: Text(context.tr('Other'))),
                        ],
                        onChanged: (v) {
                          if (v != null) update(() => type = v);
                        }),
                    const SizedBox(height: 12),
                    TextField(
                      controller: currency,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 3,
                      decoration: InputDecoration(
                        labelText: context.tr('Currency code (3 letters)'),
                        helperText: context.tr('Example: INR, USD, EUR'),
                      ),
                      onChanged: (value) {
                        final normalized = value.toUpperCase();
                        if (normalized != value) {
                          currency.value = currency.value.copyWith(
                            text: normalized,
                            selection: TextSelection.collapsed(
                                offset: normalized.length),
                          );
                        }
                        update(() {});
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: opening,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText:
                            '${context.tr('Opening balance')} (${currency.text.toUpperCase()})',
                      ),
                    ),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(context.tr('Cancel'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(context.tr('Create account'))),
                  ],
                )));
    if (ok == true && mounted) {
      final minor = _parseMinor(opening.text);
      final currencyCode = currency.text.trim().toUpperCase();
      if (name.text.trim().isEmpty ||
          minor == null ||
          !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context
                .tr('Enter a valid account name and opening balance.'))));
      } else {
        try {
          final scope = ProfileAccessScope.of(context);
          final pid = scope.databaseSession.activeProfileId!;
          final db = scope.databaseSession.activeDatabaseHandle!;
          await AccountRepository(pid, db).create(AccountRecord(
            id: ProfileId.generate().value,
            name: name.text.trim(),
            type: type,
            openingBalanceMinor: minor,
            currencyCode: currencyCode,
            accountLast4: last4.text.trim().isEmpty ? null : last4.text.trim(),
          ));
          await _refresh();
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(context.tr('Account created.'))));
        } catch (e) {
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Could not create account: $e')));
        }
      }
    }
    name.dispose();
    opening.dispose();
    last4.dispose();
    currency.dispose();
  }

  Future<void> _rename(Map<String, Object?> account) async {
    final name = TextEditingController(text: account['name'] as String);
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(context.tr('Rename account')),
              content: TextField(
                  controller: name,
                  autofocus: true,
                  decoration:
                      InputDecoration(labelText: context.tr('Account name'))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(context.tr('Cancel'))),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(context.tr('Save'))),
              ],
            ));
    if (ok == true && mounted) {
      try {
        final scope = ProfileAccessScope.of(context);
        await AccountRepository(scope.databaseSession.activeProfileId!,
                scope.databaseSession.activeDatabaseHandle!)
            .rename(account['id'] as String, name.text);
        await _refresh();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Rename failed: $e')));
      }
    }
    name.dispose();
  }

  Future<void> _editLast4(Map<String, Object?> account) async {
    final controller = TextEditingController(
      text: account['account_last4'] as String? ?? '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('Bank account suffix')),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: InputDecoration(
            labelText: context.tr('Last 4 digits (optional)'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('Save')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        final value = controller.text.trim();
        if (value.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(value)) {
          throw ArgumentError('Enter exactly four digits or leave it empty.');
        }
        final scope = ProfileAccessScope.of(context);
        await AccountRepository(
          scope.databaseSession.activeProfileId!,
          scope.databaseSession.activeDatabaseHandle!,
        ).updateAccountLast4(account['id'] as String, value);
        await _refresh();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not update account suffix: $e')),
          );
        }
      }
    }
    controller.dispose();
  }

  Future<void> _archive(Map<String, Object?> account) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(context.tr('Archive account?')),
              content: Text(context.tr(
                  'Archived accounts stay in history but cannot be selected for new transactions.')),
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
        await AccountRepository(scope.databaseSession.activeProfileId!,
                scope.databaseSession.activeDatabaseHandle!)
            .archive(account['id'] as String);
        await _refresh();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Archive failed: $e')));
      }
    }
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _loading = true);
    await _load();
  }

  Future<void> _history(Map<String, Object?> account) async {
    try {
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId!;
      final db = scope.databaseSession.activeDatabaseHandle!;
      final datePattern = await DateFormatPreferences.load();
      final rows = await TransactionRepository(pid, db)
          .list(accountId: account['id'] as String, limit: 1000);
      if (!mounted) return;
      await showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
                child: SizedBox(
                    height: MediaQuery.sizeOf(ctx).height * .65,
                    child: Column(children: [
                      Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text('${account['name']} history',
                              style: Theme.of(ctx).textTheme.titleLarge)),
                      Expanded(
                          child: rows.isEmpty
                              ? Center(
                                  child: Text(context
                                      .tr('No transactions for this account.')))
                              : ListView.builder(
                                  itemCount: rows.length,
                                  itemBuilder: (ctx, i) {
                                    final r = rows[i];
                                    final kind = r['kind'] as String;
                                    final date = DateTime.tryParse(
                                            r['occurred_at'] as String? ?? '')
                                        ?.toLocal();
                                    final amount =
                                        (r['amount_minor'] as num).toInt();
                                    final currentAccountId =
                                        account['id'] as String;
                                    final isTransferIn = kind == 'transfer' &&
                                        r['destination_account_id'] ==
                                            currentAccountId;
                                    final isTransferOut = kind == 'transfer' &&
                                        r['account_id'] == currentAccountId;
                                    final activityLabel = isTransferIn
                                        ? context.tr('Transfer in')
                                        : isTransferOut
                                            ? context.tr('Transfer out')
                                            : context.tr(kind[0].toUpperCase() +
                                                kind.substring(1));
                                    final otherAccountId = isTransferIn
                                        ? r['account_id'] as String?
                                        : isTransferOut
                                            ? r['destination_account_id']
                                                as String?
                                            : null;
                                    String? otherAccountName;
                                    for (final candidate in _accounts) {
                                      if (candidate['id'] == otherAccountId) {
                                        otherAccountName =
                                            candidate['name'] as String?;
                                        break;
                                      }
                                    }
                                    final detail = [
                                      if (date != null)
                                        DateFormatPreferences.format(
                                            date, datePattern),
                                      activityLabel,
                                      if (otherAccountName != null &&
                                          otherAccountName.isNotEmpty)
                                        isTransferIn
                                            ? '${context.tr('From')}: $otherAccountName'
                                            : '${context.tr('To')}: $otherAccountName',
                                    ].join(' • ');
                                    final sign =
                                        kind == 'income' || isTransferIn
                                            ? '+'
                                            : kind == 'expense' || isTransferOut
                                                ? '−'
                                                : '';
                                    return ListTile(
                                      title: Text(
                                        (r['note'] as String?)
                                                    ?.trim()
                                                    .isNotEmpty ==
                                                true
                                            ? r['note'] as String
                                            : activityLabel,
                                      ),
                                      subtitle: Text(detail),
                                      trailing: Text(
                                        '$sign${_money(amount, r['currency_code'] as String? ?? 'INR')}',
                                      ),
                                    );
                                  },
                                )),
                    ])),
              ));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not load account history: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('Accounts')), actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ]),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: _create,
            icon: const Icon(Icons.add),
            label: Text(context.tr('Add account'))),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_error!, textAlign: TextAlign.center)))
                : _accounts.isEmpty
                    ? Center(
                        child: Text(context
                            .tr('No accounts yet. Add your first account.')))
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                        children: [
                            for (final a in _accounts)
                              Builder(builder: (context) {
                                final id = a['id'] as String;
                                final archived = a['is_archived'] == 1;
                                final balance = _balances[id];
                                final type =
                                    a['account_type'] as String? ?? 'bank';
                                return Card(
                                    child: ListTile(
                                  onTap: () => _history(a),
                                  leading: CircleAvatar(
                                      child: Icon(type == 'cash'
                                          ? Icons.payments_outlined
                                          : type == 'savings'
                                              ? Icons.savings_outlined
                                              : Icons
                                                  .account_balance_outlined)),
                                  title: Row(children: [
                                    Expanded(
                                        child: Text(a['name'] as String,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis)),
                                    if (archived)
                                      Chip(label: Text(context.tr('Archived'))),
                                  ]),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${context.tr(type[0].toUpperCase() + type.substring(1))} • '
                                        '${context.tr('Currency')}: ${a['currency_code'] as String? ?? 'INR'}',
                                      ),
                                      Text(
                                        '${context.tr('Opening')}: ${_money(balance?.openingBalanceMinor ?? 0, a['currency_code'] as String? ?? 'INR')}',
                                      ),
                                      Text(
                                        '${context.tr('Income')}: ${_money(balance?.incomeMinor ?? 0, a['currency_code'] as String? ?? 'INR')}'
                                        '  •  ${context.tr('Expense')}: ${_money(balance?.expenseMinor ?? 0, a['currency_code'] as String? ?? 'INR')}',
                                      ),
                                      Text(
                                        '${context.tr('Transfer in')}: ${_money(balance?.transferInMinor ?? 0, a['currency_code'] as String? ?? 'INR')}'
                                        '  •  ${context.tr('Transfer out')}: ${_money(balance?.transferOutMinor ?? 0, a['currency_code'] as String? ?? 'INR')}',
                                      ),
                                      if (a['account_last4'] != null)
                                        Text('•••• ${a['account_last4']}'),
                                      Text(context.tr('Tap to view history')),
                                    ],
                                  ),
                                  isThreeLine: true,
                                  trailing: SizedBox(
                                      width: 116,
                                      child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                                _money(
                                                    balance?.currentBalanceMinor ??
                                                        0,
                                                    a['currency_code']
                                                            as String? ??
                                                        'INR'),
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w700)),
                                            PopupMenuButton<String>(
                                                padding: EdgeInsets.zero,
                                                onSelected: (v) {
                                                  if (v == 'rename') _rename(a);
                                                  if (v == 'last4')
                                                    _editLast4(a);
                                                  if (v == 'archive')
                                                    _archive(a);
                                                },
                                                itemBuilder: (_) => [
                                                      PopupMenuItem(
                                                          value: 'rename',
                                                          child: Text(context.tr(
                                                              'Rename account'))),
                                                      if (!archived)
                                                        PopupMenuItem(
                                                            value: 'last4',
                                                            child: Text(context.tr(
                                                                'Set bank account last 4 digits'))),
                                                      if (!archived)
                                                        PopupMenuItem(
                                                            value: 'archive',
                                                            child: Text(context
                                                                .tr('Archive'))),
                                                    ],
                                                child: const Icon(
                                                    Icons.more_horiz)),
                                          ])),
                                ));
                              }),
                          ]),
      );
}
