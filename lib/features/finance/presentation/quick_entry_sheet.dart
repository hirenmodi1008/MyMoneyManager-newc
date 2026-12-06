import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/preferences/date_format_preferences.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../data/finance_repositories.dart';
import '../domain/transaction_timestamp.dart';

class QuickEntrySheet extends StatefulWidget {
  const QuickEntrySheet({super.key});

  @override
  State<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

class _QuickEntrySheetState extends State<QuickEntrySheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _kind = 'expense';
  String? _accountId;
  String? _destinationId;
  String? _categoryId;
  List<Map<String, Object?>> _accounts = [];
  List<Map<String, Object?>> _categories = [];
  bool _loading = true;
  bool _saving = false;
  bool _started = false;
  String? _error;
  late DateTime _occurredAtLocal;
  String _datePattern = DateFormatPreferences.defaultPattern;

  String _newId() =>
      'txn_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32).toRadixString(16)}';

  String _currencyForAccount(String? id) {
    for (final account in _accounts) {
      if (account['id'] == id) {
        return account['currency_code'] as String? ?? 'INR';
      }
    }
    return 'INR';
  }

  String get _selectedCurrencyCode => _currencyForAccount(_accountId);

  List<Map<String, Object?>> get _eligibleDestinations => _accounts
      .where((row) =>
          row['id'] != _accountId &&
          (row['currency_code'] as String? ?? 'INR') == _selectedCurrencyCode)
      .toList();

  @override
  void initState() {
    super.initState();
    _occurredAtLocal = TransactionTimestamp.captureDeviceLocalNow();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final scope = ProfileAccessScope.of(context);
      final profileId = scope.databaseSession.activeProfileId;
      final database = scope.databaseSession.activeDatabaseHandle;
      if (profileId == null || database == null) {
        throw StateError('Unlock a profile before adding a transaction.');
      }
      final datePattern = await DateFormatPreferences.load();
      final accounts = await AccountRepository(profileId, database).list();
      final categories = _kind == 'transfer'
          ? <Map<String, Object?>>[]
          : await CategoryRepository(profileId, database).list(_kind);
      if (!mounted) return;
      setState(() {
        _datePattern = datePattern;
        _accounts = accounts;
        _categories = categories;
        if (!_accounts.any((row) => row['id'] == _accountId)) {
          _accountId =
              _accounts.isEmpty ? null : _accounts.first['id'] as String;
        }
        final sourceCurrency = _selectedCurrencyCode;
        final destinations = _accounts
            .where((row) =>
                row['id'] != _accountId &&
                (row['currency_code'] as String? ?? 'INR') == sourceCurrency)
            .toList();
        if (!destinations.any((row) => row['id'] == _destinationId)) {
          _destinationId =
              destinations.isEmpty ? null : destinations.first['id'] as String;
        }
        if (!_categories.any((row) => row['id'] == _categoryId)) {
          _categoryId =
              _categories.isEmpty ? null : _categories.first['id'] as String;
        }
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = error.toString();
        });
    }
  }

  int? _amountMinor() {
    final raw = _amount.text.trim().replaceAll(',', '');
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(raw)) return null;
    final parts = raw.split('.');
    final whole = int.tryParse(parts.first);
    if (whole == null || whole > (1 << 52)) return null;
    return whole * 100 +
        (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _chooseDate() async {
    final today = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _occurredAtLocal,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year, today.month, today.day),
      helpText: 'Transaction date',
    );
    if (selected == null || !mounted) return;
    try {
      final combined = TransactionTimestamp.combineLocalDateAndTime(
        date: selected,
        timeSource: _occurredAtLocal,
      );
      setState(() {
        _occurredAtLocal = combined;
        _error = null;
      });
    } on ArgumentError catch (error) {
      _showError(error.message?.toString() ??
          'The selected date cannot use the current local time.');
    }
  }

  Future<void> _save() async {
    final amount = _amountMinor();
    if (amount == null || amount <= 0) {
      _showError('Enter a valid amount with up to 2 decimal places.');
      return;
    }
    if (_accountId == null) {
      _showError('Create or select an account first.');
      return;
    }
    if (_kind == 'transfer' &&
        (_destinationId == null || _destinationId == _accountId)) {
      _showError('Select a different destination account.');
      return;
    }
    if (_kind != 'transfer' && _categoryId == null) {
      _showError('Create or select a category first.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final scope = ProfileAccessScope.of(context);
      final profileId = scope.databaseSession.activeProfileId;
      final database = scope.databaseSession.activeDatabaseHandle;
      if (profileId == null || database == null) {
        throw StateError('Profile is locked. Unlock it and try again.');
      }
      final account = _accounts.firstWhere((row) => row['id'] == _accountId);
      final currencyCode = account['currency_code'] as String? ?? 'INR';
      if (_kind == 'transfer') {
        final destination =
            _accounts.firstWhere((row) => row['id'] == _destinationId);
        if ((destination['currency_code'] as String? ?? 'INR') !=
            currencyCode) {
          throw StateError(
              'Transfers require accounts with the same currency.');
        }
      }
      await TransactionRepository(profileId, database).create(
        MoneyTransactionRecord(
          id: _newId(),
          kind: _kind,
          amountMinor: amount,
          currencyCode: currencyCode,
          occurredAt: TransactionTimestamp.toUtcIso8601(_occurredAtLocal),
          accountId: _accountId!,
          categoryId: _kind == 'transfer' ? null : _categoryId,
          destinationAccountId: _kind == 'transfer' ? _destinationId : null,
          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        ),
      );
      try {
        await scope.notificationRuntime.refreshActiveProfile();
      } catch (_) {
        // Quick entry must not fail after the transaction has been saved.
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _selector({
    required String label,
    required String? value,
    required List<Map<String, Object?>> rows,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      value: rows.any((row) => row['id'] == value) ? value : null,
      decoration:
          InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: [
        for (final row in rows)
          DropdownMenuItem(
            value: row['id'] as String,
            child: Text(row['name'] as String, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _saving ? null : onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottom),
        child: _loading
            ? const SizedBox(
                height: 220, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('Quick entry',
                              style: Theme.of(context).textTheme.titleLarge),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'income', label: Text('Income')),
                        ButtonSegment(value: 'expense', label: Text('Expense')),
                        ButtonSegment(
                            value: 'transfer', label: Text('Transfer')),
                      ],
                      selected: {_kind},
                      onSelectionChanged: _saving
                          ? null
                          : (selection) async {
                              setState(() {
                                _kind = selection.first;
                                _categoryId = null;
                                _loading = true;
                              });
                              await _load();
                            },
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _amount,
                      autofocus: true,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Amount',
                        prefixText: '$_selectedCurrencyCode ',
                        hintText: '0.00',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _selector(
                      label: _kind == 'transfer' ? 'From account' : 'Account',
                      value: _accountId,
                      rows: _accounts,
                      onChanged: (value) => setState(() {
                        _accountId = value;
                        final eligible = _accounts.where((row) =>
                            row['id'] != value &&
                            _currencyForAccount(row['id'] as String?) ==
                                _currencyForAccount(value));
                        if (!eligible
                            .any((row) => row['id'] == _destinationId)) {
                          _destinationId = eligible.isEmpty
                              ? null
                              : eligible.first['id'] as String;
                        }
                      }),
                    ),
                    if (_kind == 'transfer') ...[
                      const SizedBox(height: 12),
                      _selector(
                        label: 'To account',
                        value: _destinationId,
                        rows: _eligibleDestinations,
                        onChanged: (value) =>
                            setState(() => _destinationId = value),
                      ),
                      if (_eligibleDestinations.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                              'No other account uses this currency. Add an account with the same currency to transfer.'),
                        ),
                    ] else ...[
                      const SizedBox(height: 12),
                      _selector(
                        label: 'Category',
                        value: _categoryId,
                        rows: _categories,
                        onChanged: (value) =>
                            setState(() => _categoryId = value),
                      ),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _chooseDate,
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(
                        'Date: ${DateFormat(_datePattern).format(_occurredAtLocal)}',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _note,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 120,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        border: OutlineInputBorder(),
                        counterText: '',
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 6),
                      Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ],
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(_saving ? 'Saving…' : 'Save transaction'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
