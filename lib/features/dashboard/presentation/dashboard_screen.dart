import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/preferences/date_format_preferences.dart';
import 'package:intl/intl.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/profiles/profile_access_scope.dart';
import '../../finance/data/finance_repositories.dart';
import '../../finance/presentation/quick_entry_sheet.dart';
import '../../profiles/domain/profile.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _loading = true;
  String? _error;
  String _profileName = 'No profile selected';
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, int> _balances = {};
  List<AccountBalance> _accountBalances = [];
  Map<String, Map<String, int>> _cashFlow = {};
  List<Map<String, Object?>> _recent = [];
  Map<String, String> _accountNames = {};
  Map<String, String> _categoryNames = {};
  String _datePattern = DateFormatPreferences.defaultPattern;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _load();
  }

  Future<void> _load() async {
    try {
      final scope = ProfileAccessScope.of(context);
      final datePattern = await DateFormatPreferences.load();
      final profileId = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (profileId == null || db == null) {
        if (mounted)
          setState(() {
            _loading = false;
            _error =
                'Select and unlock a profile to see your financial summary.';
          });
        return;
      }
      final profiles = await scope.registry.listProfiles();
      FinanceProfile? active;
      for (final p in profiles) {
        if (p.id == profileId.value) {
          active = p;
          break;
        }
      }
      final accountRepo = AccountRepository(profileId, db);
      final accounts = await accountRepo.list();
      final accountNames = {
        for (final account in accounts)
          account['id'] as String: account['name'] as String,
      };
      final balances = <String, int>{};
      final accountBalances = await accountRepo.allBalances();
      for (final balance in accountBalances) {
        balances[balance.currencyCode] =
            (balances[balance.currencyCode] ?? 0) + balance.currentBalanceMinor;
      }
      final monthStart = DateTime(_selectedMonth.year, _selectedMonth.month);
      final nextMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
      final txnRepo = TransactionRepository(profileId, db);
      final cashFlow = await txnRepo.cashFlowTotalsByCurrency(
        fromUtc: monthStart.toUtc().toIso8601String(),
        toUtc: nextMonth.toUtc().toIso8601String(),
      );
      final recent = await txnRepo.list(limit: 5);
      final categories = await db.query('categories', where: 'is_archived = 0');
      final categoryNames = {
        for (final c in categories) c['id'] as String: c['name'] as String
      };
      if (!mounted) return;
      setState(() {
        _profileName = active?.name ?? 'Active profile';
        _balances = balances;
        _accountBalances = accountBalances;
        _cashFlow = cashFlow;
        _recent = recent;
        _accountNames = accountNames;
        _categoryNames = categoryNames;
        _datePattern = datePattern;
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
    if (!mounted) return;
    setState(() => _loading = true);
    await _load();
  }

  String _money(int minor, [String currency = 'INR']) {
    final symbol = currency == 'INR' ? '₹' : '$currency ';
    final abs = minor.abs();
    return '${minor < 0 ? '−' : ''}$symbol${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
  }

  String _flowLabel(String key) {
    if (_cashFlow.isEmpty) return '₹0.00';
    return _cashFlow.entries
        .where((entry) => (entry.value[key] ?? 0) != 0)
        .map((entry) => _money(entry.value[key] ?? 0, entry.key))
        .join('  •  ');
  }

  String get _balanceLabel {
    if (_balances.isEmpty) return '₹0.00';
    return _balances.entries.map((e) => _money(e.value, e.key)).join('  •  ');
  }

  String get _netFlowLabel {
    final currencies = <String>{
      ..._cashFlow.keys,
    };
    if (currencies.isEmpty) return '₹0.00';
    return currencies.map((currency) {
      final totals = _cashFlow[currency] ?? const <String, int>{};
      final net =
          (totals['income_minor'] ?? 0) - (totals['expense_minor'] ?? 0);
      return _money(net, currency);
    }).join('  •  ');
  }

  Future<void> _changeMonth(int offset) async {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + offset);
    final current = DateTime(DateTime.now().year, DateTime.now().month);
    if (next.isAfter(current)) return;
    setState(() {
      _selectedMonth = next;
      _loading = true;
    });
    await _load();
  }

  String _date(Object? value) {
    final date = DateTime.tryParse(value as String? ?? '')?.toLocal();
    if (date == null) return '';
    return DateFormat(_datePattern).format(date);
  }

  Future<void> _quickEntry() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const QuickEntrySheet(),
    );
    if (saved == true && mounted) await _refresh();
  }

  Future<void> _open(String route) async {
    await context.push(route);
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tr = context.tr;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: _loading || _error != null ? null : _quickEntry,
        tooltip: 'Quick entry',
        child: const Icon(Icons.add_rounded),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: SafeArea(
        child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          children: [
            Row(children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(tr('Good day'),
                        style: textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant)),
                    Text('My Money Manager',
                        style: textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ])),
              IconButton(
                  tooltip: tr('Quick entry'),
                  onPressed: _quickEntry,
                  icon: const Icon(Icons.add_circle_outline)),
              IconButton(
                  tooltip: tr('Settings'),
                  onPressed: () => _open('/settings'),
                  icon: const Icon(Icons.settings_outlined)),
              IconButton(
                  tooltip: tr('Refresh dashboard'),
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh)),
              CircleAvatar(
                  backgroundColor: AppColors.gold.withValues(alpha: .18),
                  child: const Icon(Icons.account_balance_wallet_outlined,
                      color: AppColors.indigo)),
            ]),
            const SizedBox(height: 22),
            Row(
              children: [
                IconButton(
                  tooltip: tr('Previous month'),
                  onPressed: () => _changeMonth(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      DateFormat('MMMM yyyy',
                              Localizations.localeOf(context).toLanguageTag())
                          .format(_selectedMonth),
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr('Next month'),
                  onPressed: _selectedMonth.year == DateTime.now().year &&
                          _selectedMonth.month == DateTime.now().month
                      ? null
                      : () => _changeMonth(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Card(
              color: AppColors.indigo,
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: _loading
                    ? const Center(
                        child: Padding(
                            padding: EdgeInsets.all(18),
                            child:
                                CircularProgressIndicator(color: Colors.white)))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Row(children: [
                              const Icon(Icons.person_outline,
                                  color: Colors.white70),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: Text(_profileName,
                                      style: textTheme.titleMedium
                                          ?.copyWith(color: Colors.white)))
                            ]),
                            const SizedBox(height: 20),
                            Text(tr('Current account balances'),
                                style: TextStyle(color: Colors.white70)),
                            const SizedBox(height: 5),
                            Text(_balanceLabel,
                                style: textTheme.headlineSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 18),
                            Row(children: [
                              Expanded(
                                  child: _Summary(
                                      label: tr('Income'),
                                      value: _flowLabel('income_minor'),
                                      icon: Icons.south_west,
                                      color: const Color(0xFF9DE0B9))),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: _Summary(
                                      label: tr('Expense'),
                                      value: _flowLabel('expense_minor'),
                                      icon: Icons.north_east,
                                      color: const Color(0xFFFFB5B5))),
                            ]),
                            const SizedBox(height: 14),
                            _Summary(
                              label:
                                  'Net cash flow for ${DateFormat('MMMM yyyy', Localizations.localeOf(context).toLanguageTag()).format(_selectedMonth)}',
                              value: _netFlowLabel,
                              icon: Icons.account_balance_outlined,
                              color: Colors.white,
                            ),
                            if (_balances.length > 1)
                              Padding(
                                padding: EdgeInsets.only(top: 10),
                                child: Text(
                                    tr(
                                        'Balances are shown separately by currency. No currency conversion is applied.'),
                                    style: TextStyle(
                                        color: Colors.white70, fontSize: 11)),
                              ),
                          ]),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (!_loading && _error == null && _accountBalances.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                tr('Account balances'),
                style:
                    textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final accountBalance in _accountBalances)
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.account_balance_wallet_outlined),
                    ),
                    title: Text(
                      _accountNames[accountBalance.accountId] ?? tr('Account'),
                    ),
                    subtitle: Text(accountBalance.currencyCode),
                    trailing: Text(
                      _money(accountBalance.currentBalanceMinor,
                          accountBalance.currencyCode),
                      style: textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 22),
            Text(tr('Quick actions'),
                style: textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: _QuickAction(
                      label: tr('Income'),
                      icon: Icons.add_circle_outline,
                      color: AppColors.income,
                      onTap: () => _open('/transaction/new/income'))),
              const SizedBox(width: 10),
              Expanded(
                  child: _QuickAction(
                      label: tr('Expense'),
                      icon: Icons.remove_circle_outline,
                      color: AppColors.expense,
                      onTap: () => _open('/transaction/new/expense'))),
              const SizedBox(width: 10),
              Expanded(
                  child: _QuickAction(
                      label: tr('Transfer'),
                      icon: Icons.swap_horiz,
                      color: AppColors.transfer,
                      onTap: () => _open('/transaction/new/transfer'))),
            ]),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _Shortcut(
                  label: tr('Accounts'),
                  icon: Icons.account_balance_wallet_outlined,
                  onTap: () => _open('/accounts')),
              _Shortcut(
                  label: tr('Categories'),
                  icon: Icons.category_outlined,
                  onTap: () => _open('/categories')),
              _Shortcut(
                  label: tr('Notifications'),
                  icon: Icons.notifications_outlined,
                  onTap: () => _open('/notifications/settings')),
              _Shortcut(
                  label: tr('Budgets'),
                  icon: Icons.pie_chart_outline,
                  onTap: () => _open('/budgets')),
              _Shortcut(
                  label: tr('Reports'),
                  icon: Icons.bar_chart_outlined,
                  onTap: () => _open('/reports')),
              _Shortcut(
                  label: tr('Data integrity'),
                  icon: Icons.fact_check_outlined,
                  onTap: () => _open('/integrity')),
              _Shortcut(
                  label: tr('Ledger'),
                  icon: Icons.people_alt_outlined,
                  onTap: () => _open('/ledger')),
              _Shortcut(
                  label: tr('Reminders'),
                  icon: Icons.event_repeat,
                  onTap: () => _open('/recurring')),
            ]),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(
                  child: Text(tr('Recent transactions'),
                      style: textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700))),
              TextButton.icon(
                  onPressed: () => _open('/transactions'),
                  icon: const Icon(Icons.history),
                  label: Text(tr('View all'))),
            ]),
            const SizedBox(height: 10),
            if (_loading)
              const Center(
                  child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator()))
            else if (_recent.isEmpty)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(children: [
                        Icon(Icons.receipt_long_outlined,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(tr(
                                'No transactions yet. Add your first income or expense.'))),
                      ])))
            else ...[
              for (final row in _recent)
                _RecentTransaction(
                  row: row,
                  date: _date(row['occurred_at']),
                  account: _accountNames[row['account_id']] ?? 'Account',
                  destinationAccount:
                      _accountNames[row['destination_account_id']] ?? '',
                  category: _categoryNames[row['category_id']] ?? '',
                  money: _money(
                    (row['amount_minor'] as num).toInt(),
                    (row['currency_code'] as String?) ?? 'INR',
                  ),
                ),
            ],
            if (_error == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                    'Income and expense totals use the selected calendar month. Transfers are excluded. Account balances show current balances.',
                    style: textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(
      {required this.label,
      required this.value,
      required this.icon,
      required this.color});
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 7),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
          Text(value,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w700)),
        ])),
      ]);
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(
      {required this.label,
      required this.icon,
      required this.color,
      required this.onTap});
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
          child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
            child: Column(children: [
              Icon(icon, color: color, size: 26),
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            ])),
      ));
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(
      {required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ActionChip(
      avatar: Icon(icon, size: 18), label: Text(label), onPressed: onTap);
}

class _RecentTransaction extends StatelessWidget {
  const _RecentTransaction({
    required this.row,
    required this.date,
    required this.account,
    required this.destinationAccount,
    required this.category,
    required this.money,
  });
  final Map<String, Object?> row;
  final String date;
  final String account;
  final String destinationAccount;
  final String category;
  final String money;
  @override
  Widget build(BuildContext context) {
    final kind = row['kind'] as String;
    final note = (row['note'] as String?)?.trim();
    final color = kind == 'income'
        ? AppColors.income
        : kind == 'expense'
            ? AppColors.expense
            : AppColors.transfer;
    final sign = kind == 'income'
        ? '+'
        : kind == 'expense'
            ? '−'
            : '';
    return Card(
        child: ListTile(
      leading: CircleAvatar(
          child: Icon(
              kind == 'income'
                  ? Icons.south_west
                  : kind == 'expense'
                      ? Icons.north_east
                      : Icons.swap_horiz,
              color: color)),
      title: Text(note?.isNotEmpty == true ? note! : kind.toUpperCase(),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
          [
            date,
            if (category.isNotEmpty) category,
            kind == 'transfer' && destinationAccount.isNotEmpty
                ? '$account → $destinationAccount'
                : account,
          ].where((v) => v.isNotEmpty).join(' • '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis),
      trailing: Text('$sign$money',
          style: TextStyle(color: color, fontWeight: FontWeight.w700)),
    ));
  }
}
