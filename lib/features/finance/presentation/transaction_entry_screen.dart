import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/profiles/profile_access_scope.dart';
import '../data/finance_repositories.dart';
import '../domain/transaction_timestamp.dart';
import 'package:intl/intl.dart';
import '../../../core/preferences/date_format_preferences.dart';
import '../../../core/localization/app_strings.dart';

class TransactionEntryScreen extends StatefulWidget {
  const TransactionEntryScreen({
    super.key,
    this.initialKind = 'expense',
    this.initialAmount,
    this.initialNote,
    this.initialReference,
    this.initialAccountId,
    this.initialLocalDateTime,
  });
  final String initialKind;
  final String? initialAmount;
  final String? initialNote;
  final String? initialReference;
  final String? initialAccountId;
  final String? initialLocalDateTime;
  @override
  State<TransactionEntryScreen> createState() => _TransactionEntryScreenState();
}

class _TransactionEntryScreenState extends State<TransactionEntryScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _reference = TextEditingController();
  String _kind = 'expense';
  String? _account, _destination, _category;
  DateTime _date = TransactionTimestamp.captureDeviceLocalNow();
  List<Map<String, Object?>> _accounts = [], _categories = [];
  bool _loading = true, _saving = false;
  String _datePattern = DateFormatPreferences.defaultPattern;
  String? _loadError;
  String _id(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32).toRadixString(16)}';

  String get _selectedCurrencyCode {
    for (final account in _accounts) {
      if (account['id'] == _account) {
        final code = account['currency_code'] as String?;
        if (code != null && RegExp(r'^[A-Z]{3}$').hasMatch(code)) {
          return code;
        }
      }
    }
    return 'INR';
  }

  String _currencyForAccount(String? id) {
    for (final account in _accounts) {
      if (account['id'] == id) {
        return account['currency_code'] as String? ?? 'INR';
      }
    }
    return 'INR';
  }

  Map<String, Object?>? _accountById(
      List<Map<String, Object?>> accounts, String? id) {
    for (final account in accounts) {
      if (account['id'] == id) return account;
    }
    return null;
  }

  List<Map<String, Object?>> get _eligibleDestinations => _accounts
      .where((account) =>
          account['id'] != _account &&
          _currencyForAccount(account['id'] as String?) ==
              _selectedCurrencyCode)
      .toList();

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind;
    _amount.text = widget.initialAmount ?? '';
    _note.text = widget.initialNote ?? '';
    _reference.text = widget.initialReference ?? '';
    _date = DateTime.tryParse(widget.initialLocalDateTime ?? '') ?? _date;
    _account = widget.initialAccountId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _datePattern = await DateFormatPreferences.load();
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (pid == null || db == null)
        throw StateError('No unlocked profile. Open a profile first.');
      final accounts = await AccountRepository(pid, db).list();
      final categories = _kind == 'transfer'
          ? <Map<String, Object?>>[]
          : await CategoryRepository(pid, db).list(_kind);
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _categories = categories;
        if (!accounts.any((a) => a['id'] == _account))
          _account = accounts.isEmpty ? null : accounts.first['id'] as String;
        final source = _accountById(accounts, _account);
        final sourceCurrency = source?['currency_code'] as String? ?? 'INR';
        final destinations = accounts
            .where((a) =>
                a['id'] != _account && a['currency_code'] == sourceCurrency)
            .toList();
        if (!destinations.any((a) => a['id'] == _destination)) {
          _destination =
              destinations.isEmpty ? null : destinations.first['id'] as String;
        }
        if (!categories.any((c) => c['id'] == _category))
          _category =
              categories.isEmpty ? null : categories.first['id'] as String;
        _loading = false;
        _loadError = null;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _loadError = e.toString();
        });
    }
  }

  int? _minor(String raw) {
    final v = raw.trim().replaceAll(',', '');
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(v)) return null;
    final p = v.split('.');
    final whole = int.tryParse(p[0]);
    if (whole == null || whole > (1 << 52)) return null;
    return whole * 100 + (p.length == 1 ? 0 : int.parse(p[1].padRight(2, '0')));
  }

  void _error(Object e) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('Could not complete: $e')));

  Future<void> _selectTransactionDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selectedDate == null || !mounted) return;

    try {
      final combined = TransactionTimestamp.combineLocalDateAndTime(
        date: selectedDate,
        timeSource: _date,
      );
      setState(() => _date = combined);
    } on ArgumentError {
      _showInvalidLocalTimeMessage();
    } catch (e) {
      _error(e);
    }
  }

  Future<void> _selectTransactionTime() async {
    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (selectedTime == null || !mounted) return;

    try {
      final combined = TransactionTimestamp.combineLocalDateAndClock(
        date: _date,
        hour: selectedTime.hour,
        minute: selectedTime.minute,
      );
      setState(() => _date = combined);
    } on ArgumentError {
      _showInvalidLocalTimeMessage();
    } catch (e) {
      _error(e);
    }
  }

  void _showInvalidLocalTimeMessage() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'That local time does not exist because the device clock changes at that time. Choose another time.',
        ),
      ),
    );
  }

  Future<void> _addAccount() async {
    final name = TextEditingController();
    final currency = TextEditingController(text: _selectedCurrencyCode);
    String type = 'bank';
    final result = await showDialog<(String, String, String)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(ctx.tr('Add account')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(labelText: ctx.tr('Account name')),
              ),
              DropdownButtonFormField<String>(
                value: type,
                decoration: InputDecoration(labelText: ctx.tr('Account type')),
                items: [
                  DropdownMenuItem(value: 'bank', child: Text(ctx.tr('Bank'))),
                  DropdownMenuItem(value: 'cash', child: Text(ctx.tr('Cash'))),
                  DropdownMenuItem(
                      value: 'savings', child: Text(ctx.tr('Savings'))),
                  DropdownMenuItem(
                      value: 'credit', child: Text(ctx.tr('Credit'))),
                  DropdownMenuItem(
                      value: 'other', child: Text(ctx.tr('Other'))),
                ],
                onChanged: (v) {
                  if (v != null) update(() => type = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: currency,
                textCapitalization: TextCapitalization.characters,
                maxLength: 3,
                decoration: InputDecoration(
                  labelText: ctx.tr('Currency code (3 letters)'),
                  helperText: ctx.tr('Example: INR, USD, EUR'),
                ),
                onChanged: (value) {
                  final normalized = value.toUpperCase();
                  if (normalized != value) {
                    currency.value = currency.value.copyWith(
                      text: normalized,
                      selection:
                          TextSelection.collapsed(offset: normalized.length),
                    );
                  }
                  update(() {});
                },
              ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                ctx,
                (name.text.trim(), type, currency.text.trim().toUpperCase()),
              ),
              child: Text(ctx.tr('Add')),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    final currencyCode = result?.$3 ?? '';
    currency.dispose();
    if (result == null || result.$1.isEmpty || !mounted) return;
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      _error(context.tr('Enter a valid three-letter currency code.'));
      return;
    }
    try {
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId!;
      final db = scope.databaseSession.activeDatabaseHandle!;
      await AccountRepository(pid, db).create(AccountRecord(
        id: _id('acc'),
        name: result.$1,
        type: result.$2,
        openingBalanceMinor: 0,
        currencyCode: currencyCode,
      ));
      setState(() => _loading = true);
      await _load();
    } catch (e) {
      _error(e);
    }
  }

  Future<void> _addCategory() async {
    final name = TextEditingController();
    final result = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(ctx.tr('Add $_kind category')),
                content: TextField(
                    controller: name,
                    autofocus: true,
                    decoration:
                        InputDecoration(labelText: ctx.tr('Category name'))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(ctx.tr('Cancel'))),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, name.text.trim()),
                      child: Text(ctx.tr('Add')))
                ]));
    name.dispose();
    if (result == null || result.isEmpty || !mounted) return;
    try {
      final s = ProfileAccessScope.of(context);
      final pid = s.databaseSession.activeProfileId!;
      final db = s.databaseSession.activeDatabaseHandle!;
      await CategoryRepository(pid, db)
          .create(CategoryRecord(id: _id('cat'), name: result, kind: _kind));
      setState(() => _loading = true);
      await _load();
    } catch (e) {
      _error(e);
    }
  }

  Future<void> _save() async {
    final amount = _minor(_amount.text);
    if (amount == null || amount <= 0) {
      _error('Enter a valid amount with up to 2 decimal places.');
      return;
    }
    if (_account == null) {
      _error('Add or select an account.');
      return;
    }
    if (_kind == 'transfer' &&
        (_destination == null || _destination == _account)) {
      _error('Choose a different destination account.');
      return;
    }
    final sourceAccount = _accountById(_accounts, _account);
    if (sourceAccount == null) {
      _error('Select a valid source account.');
      return;
    }
    final currencyCode = sourceAccount['currency_code'] as String? ?? 'INR';
    if (_kind == 'transfer') {
      final destinationAccount = _accountById(_accounts, _destination);
      if (destinationAccount == null ||
          destinationAccount['currency_code'] != currencyCode) {
        _error(context.tr('Transfer accounts must use the same currency.'));
        return;
      }
    }
    if (_kind != 'transfer' && _category == null) {
      _error('Add or select a category.');
      return;
    }
    setState(() => _saving = true);
    try {
      final s = ProfileAccessScope.of(context);
      final pid = s.databaseSession.activeProfileId;
      final db = s.databaseSession.activeDatabaseHandle;
      if (pid == null || db == null)
        throw StateError('Profile is locked. Reopen it and try again.');
      await TransactionRepository(pid, db).create(MoneyTransactionRecord(
        id: _id('txn'),
        kind: _kind,
        amountMinor: amount,
        occurredAt: TransactionTimestamp.toUtcIso8601(_date),
        accountId: _account!,
        currencyCode: currencyCode,
        categoryId: _kind == 'transfer' ? null : _category,
        destinationAccountId: _kind == 'transfer' ? _destination : null,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        referenceCode:
            _reference.text.trim().isEmpty ? null : _reference.text.trim(),
      ));
      try {
        await s.notificationRuntime.refreshActiveProfile();
      } catch (_) {
        // The saved transaction remains valid if notification services fail.
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Transaction saved.'))));
      Navigator.of(context).pop(true);
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
        appBar: AppBar(title: Text(context.tr('Add transaction'))),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline, size: 40),
                          const SizedBox(height: 12),
                          Text(
                            context.tr('Could not load transaction setup:'),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          SelectableText(
                            _loadError!,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _saving
                                ? null
                                : () {
                                    setState(() => _loading = true);
                                    _load();
                                  },
                            icon: const Icon(Icons.refresh),
                            label: Text(context.tr('Retry')),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(padding: const EdgeInsets.all(20), children: [
                SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                          value: 'income',
                          label: Text(context.tr('Income')),
                          icon: Icon(Icons.south_west)),
                      ButtonSegment(
                          value: 'expense',
                          label: Text(context.tr('Expense')),
                          icon: Icon(Icons.north_east)),
                      ButtonSegment(
                          value: 'transfer',
                          label: Text(context.tr('Transfer')),
                          icon: Icon(Icons.swap_horiz))
                    ],
                    selected: {
                      _kind
                    },
                    onSelectionChanged: _saving
                        ? null
                        : (v) async {
                            setState(() {
                              _kind = v.first;
                              _category = null;
                              _loading = true;
                            });
                            await _load();
                          }),
                const SizedBox(height: 20),
                TextField(
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: context.tr('Amount'),
                    prefixText: '$_selectedCurrencyCode ',
                    hintText: '0.00',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                _dropdown(
                  context.tr('From account'),
                  _account,
                  _accounts,
                  (v) => setState(() {
                    _account = v;
                    final valid = _accounts
                        .where((a) =>
                            a['id'] != v &&
                            _currencyForAccount(a['id'] as String?) ==
                                _currencyForAccount(v))
                        .toList();
                    if (!valid.any((a) => a['id'] == _destination)) {
                      _destination =
                          valid.isEmpty ? null : valid.first['id'] as String;
                    }
                  }),
                  _addAccount,
                ),
                if (_kind == 'transfer') ...[
                  const SizedBox(height: 16),
                  _dropdown(
                    context.tr('To account'),
                    _destination,
                    _eligibleDestinations,
                    (v) => setState(() => _destination = v),
                    _addAccount,
                  ),
                  if (_eligibleDestinations.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        context.tr(
                            'No other account uses this currency. Add an account with the same currency to transfer.'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ] else ...[
                  const SizedBox(height: 16),
                  _dropdown(context.tr('Category'), _category, _categories,
                      (v) => setState(() => _category = v), _addCategory)
                ],
                const SizedBox(height: 16),
                Card(
                    child: Column(children: [
                  Semantics(
                    button: true,
                    label: context.tr('Select transaction date'),
                    value: DateFormat(_datePattern).format(_date),
                    child: ListTile(
                        leading: const Icon(Icons.calendar_month_outlined),
                        title: Text(context.tr('Date')),
                        subtitle: Text(DateFormat(_datePattern).format(_date)),
                        trailing: const Icon(Icons.edit_calendar_outlined),
                        onTap: _saving ? null : _selectTransactionDate),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  Semantics(
                    button: true,
                    label: context.tr('Select transaction time'),
                    value: MaterialLocalizations.of(context).formatTimeOfDay(
                      TimeOfDay.fromDateTime(_date),
                      alwaysUse24HourFormat:
                          MediaQuery.of(context).alwaysUse24HourFormat,
                    ),
                    child: ListTile(
                        leading: const Icon(Icons.schedule_outlined),
                        title: Text(context.tr('Time')),
                        subtitle: Text(
                          MaterialLocalizations.of(context).formatTimeOfDay(
                            TimeOfDay.fromDateTime(_date),
                            alwaysUse24HourFormat:
                                MediaQuery.of(context).alwaysUse24HourFormat,
                          ),
                        ),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: _saving ? null : _selectTransactionTime),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Semantics(
                        button: true,
                        label: 'Use current device date and time',
                        hint:
                            'Sets the transaction date and time to the current device-local time',
                        child: TextButton.icon(
                          onPressed: _saving
                              ? null
                              : () => setState(
                                    () => _date = TransactionTimestamp
                                        .captureDeviceLocalNow(),
                                  ),
                          icon: const Icon(Icons.my_location_outlined),
                          label: Text(context.tr('Use current date & time')),
                        ),
                      ),
                    ),
                  ),
                ])),
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Device time zone offset: ${TransactionTimestamp.formatDeviceUtcOffset(_date)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: SelectableText(
                              'Stored timestamp (UTC): ${TransactionTimestamp.toUtcIso8601(_date)}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                            ),
                          ),
                          IconButton(
                            tooltip: context.tr('Copy UTC timestamp'),
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              final timestamp =
                                  TransactionTimestamp.toUtcIso8601(_date);
                              try {
                                await Clipboard.setData(
                                    ClipboardData(text: timestamp));
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        context.tr('UTC timestamp copied.')),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              } catch (e) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(context
                                        .tr('Could not copy UTC timestamp.')),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(
                              Icons.copy_outlined,
                              semanticLabel: 'Copy UTC timestamp',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                    controller: _note,
                    maxLines: 2,
                    decoration: InputDecoration(
                        labelText: context.tr('Note (optional)'),
                        border: const OutlineInputBorder())),
                const SizedBox(height: 16),
                TextField(
                    controller: _reference,
                    decoration: InputDecoration(
                        labelText: context.tr('Reference / UTR (optional)'),
                        border: const OutlineInputBorder())),
                if (_loadError != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child:
                          Text(_loadError!, style: TextStyle(color: cs.error))),
                const SizedBox(height: 22),
                FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.check),
                    label: Text(_saving
                        ? context.tr('Saving…')
                        : context.tr('Save transaction')),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52))),
                const SizedBox(height: 12),
                Text(
                    context.tr(
                        'Transfers are account-to-account movements, not income or expense.'),
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant)),
              ]));
  }

  Widget _dropdown(
          String label,
          String? selected,
          List<Map<String, Object?>> items,
          ValueChanged<String?> onChanged,
          VoidCallback onAdd) =>
      InputDecorator(
        decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4)),
        child: Row(children: [
          Expanded(
              child: items.isEmpty
                  ? Text(context.tr('No entries yet'))
                  : DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                          isExpanded: true,
                          value: items.any((e) => e['id'] == selected)
                              ? selected
                              : null,
                          hint: Text(context.tr('Select $label')),
                          items: items
                              .map((e) => DropdownMenuItem(
                                  value: e['id'] as String,
                                  child: Text(e['name'] as String,
                                      overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: onChanged))),
          IconButton(
              onPressed: onAdd,
              tooltip: context.tr('Add new'),
              icon: const Icon(Icons.add_circle_outline))
        ]),
      );
}
