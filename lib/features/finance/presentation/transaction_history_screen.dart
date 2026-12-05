import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:file_picker/file_picker.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../data/finance_repositories.dart';
import '../data/encrypted_attachment_service.dart';
import '../domain/transaction_timestamp.dart';
import 'package:intl/intl.dart';
import '../../../core/preferences/date_format_preferences.dart';
import '../../../core/localization/app_strings.dart';

class TransactionHistoryScreen extends StatefulWidget {
  const TransactionHistoryScreen({super.key});
  @override
  State<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen> {
  bool _loading = true;
  String _datePattern = DateFormatPreferences.defaultPattern;
  String? _error;
  String _kind = 'all';
  String _query = '';
  String _accountFilter = 'all';
  String _categoryFilter = 'all';
  String _currencyFilter = 'all';
  DateTime? _fromDate;
  DateTime? _toDate;
  String _minAmount = '';
  String _maxAmount = '';
  static const int _historyPageSize = 200;
  bool _loadingOlder = false;
  bool _filterLoading = false;
  int _filterRequestId = 0;
  Timer? _searchDebounce;
  bool _hasOlder = false;
  List<Map<String, Object?>> _rows = [];
  Map<String, String> _accounts = {};
  Map<String, String> _categories = {};
  List<String> _currencies = const <String>[];
  final Set<String> _selectedIds = <String>{};

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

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
        throw StateError('Unlock a profile to view its transactions.');
      final accounts =
          await AccountRepository(pid, db).list(includeArchived: true);
      final currencies = accounts
          .map((a) => a['currency_code'] as String?)
          .whereType<String>()
          .where((code) => RegExp(r'^[A-Z]{3}$').hasMatch(code))
          .toSet()
          .toList()
        ..sort();
      final categories = await db.query('categories',
          where: 'is_archived = 0', orderBy: 'name COLLATE NOCASE ASC');
      final rows = await _queryHistoryPage();
      if (!mounted) return;
      setState(() {
        _accounts = {
          for (final a in accounts) a['id'] as String: a['name'] as String
        };
        _currencies = currencies;
        _categories = {
          for (final c in categories) c['id'] as String: c['name'] as String
        };
        _rows = rows;
        _selectedIds.clear();
        _hasOlder = rows.length == _historyPageSize;
        _loadingOlder = false;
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

  String? _localDateStartUtc(DateTime? date) {
    if (date == null) return null;
    return DateTime(date.year, date.month, date.day).toUtc().toIso8601String();
  }

  String? _localDateEndExclusiveUtc(DateTime? date) {
    if (date == null) return null;
    return DateTime(date.year, date.month, date.day + 1)
        .toUtc()
        .toIso8601String();
  }

  Future<List<Map<String, Object?>>> _queryHistoryPage({
    Map<String, Object?>? cursor,
  }) async {
    final scope = ProfileAccessScope.of(context);
    final pid = scope.databaseSession.activeProfileId;
    final db = scope.databaseSession.activeDatabaseHandle;
    if (pid == null || db == null) {
      throw StateError('Unlock a profile to view its transactions.');
    }
    final minMinor = _minAmount.trim().isEmpty ? null : _parseMinor(_minAmount);
    final maxMinor = _maxAmount.trim().isEmpty ? null : _parseMinor(_maxAmount);
    if ((_minAmount.trim().isNotEmpty && minMinor == null) ||
        (_maxAmount.trim().isNotEmpty && maxMinor == null) ||
        (minMinor != null && maxMinor != null && minMinor > maxMinor)) {
      return <Map<String, Object?>>[];
    }
    return TransactionRepository(pid, db).searchPage(
      kind: _kind,
      accountId: _accountFilter,
      categoryId: _categoryFilter,
      currencyCode: _currencyFilter,
      fromUtc: _localDateStartUtc(_fromDate),
      toUtc: _localDateEndExclusiveUtc(_toDate),
      minAmountMinor: minMinor,
      maxAmountMinor: maxMinor,
      query: _query,
      beforeOccurredAt: cursor?['occurred_at'] as String?,
      beforeCreatedAt: cursor?['created_at'] as String?,
      beforeId: cursor?['id'] as String?,
      pageSize: _historyPageSize,
    );
  }

  Future<void> _reloadForFilters() async {
    final requestId = ++_filterRequestId;
    if (mounted)
      setState(() {
        _filterLoading = true;
        _loadingOlder = false;
        _selectedIds.clear();
      });
    try {
      final page = await _queryHistoryPage();
      if (!mounted || requestId != _filterRequestId) return;
      setState(() {
        _rows = page;
        _hasOlder = page.length == _historyPageSize;
        _filterLoading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _filterRequestId) return;
      setState(() => _filterLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                '${context.tr('Could not apply transaction filters:')} $e')),
      );
    }
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || !_hasOlder || _rows.isEmpty) return;
    final scope = ProfileAccessScope.of(context);
    final pid = scope.databaseSession.activeProfileId;
    final db = scope.databaseSession.activeDatabaseHandle;
    if (pid == null || db == null) return;
    final last = _rows.last;
    final requestId = _filterRequestId;
    setState(() => _loadingOlder = true);
    try {
      final page = await _queryHistoryPage(cursor: last);
      if (!mounted || requestId != _filterRequestId) return;
      setState(() {
        _rows.addAll(page);
        _hasOlder = page.length == _historyPageSize;
        _loadingOlder = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loadingOlder = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  '${context.tr('Could not load older transactions:')} $e')),
        );
      }
    }
  }

  String _formatDate(DateTime value) => DateFormat(_datePattern).format(value);

  String _formatCreatedAt(Object? raw) {
    final parsed = DateTime.tryParse(raw as String? ?? '')?.toLocal();
    return parsed == null ? '' : _formatDateTime(parsed);
  }

  String _formatDateTime(DateTime value) {
    final date = _formatDate(value);
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(value),
      alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat,
    );
    return '$date $time';
  }

  String _money(Object? value, Object? currencyValue) {
    final minor = (value as num?)?.toInt() ?? 0;
    final rawCurrency = currencyValue as String? ?? 'INR';
    final currency =
        RegExp(r'^[A-Z]{3}$').hasMatch(rawCurrency) ? rawCurrency : 'INR';
    return NumberFormat.currency(
      name: currency,
      symbol: currency,
      decimalDigits: 2,
    ).format(minor / 100);
  }

  List<Map<String, Object?>> get _visible => _rows;

  Future<void> _pickDate({required bool from}) async {
    final current = from ? _fromDate : _toDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        if (from)
          _fromDate = picked;
        else
          _toDate = picked;
      });
      _reloadForFilters();
    }
  }

  void _clearFilters() {
    setState(() {
      _kind = 'all';
      _accountFilter = 'all';
      _categoryFilter = 'all';
      _currencyFilter = 'all';
      _fromDate = null;
      _toDate = null;
      _minAmount = '';
      _maxAmount = '';
      _query = '';
    });
    _reloadForFilters();
  }

  int? _parseMinor(String raw) {
    final value = raw.trim().replaceAll(',', '');
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value)) return null;
    final parts = value.split('.');
    final whole = int.tryParse(parts[0]);
    if (whole == null || whole > (1 << 52)) return null;
    return whole * 100 +
        (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
  }

  EncryptedAttachmentService _attachmentService() {
    final scope = ProfileAccessScope.of(context);
    final pid = scope.databaseSession.activeProfileId;
    final db = scope.databaseSession.activeDatabaseHandle;
    if (pid == null || db == null) throw StateError('Unlock a profile first.');
    return EncryptedAttachmentService(profileId: pid, database: db);
  }

  Future<void> _addReceipt(String transactionId) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
        allowMultiple: false,
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final filePath = file.path;
      if (filePath == null)
        throw StateError('The selected file path is unavailable.');
      final ext = (file.extension ?? '').toLowerCase();
      final mediaType = ext == 'pdf' ? 'application/pdf' : 'image/$ext';
      await _attachmentService().add(
        transactionId: transactionId,
        sourcePath: filePath,
        fileName: file.name,
        mediaType: mediaType,
      );
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.tr('Receipt encrypted and attached.'))));
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not attach receipt: $e')));
    }
  }

  Future<void> _showAttachments(String transactionId) async {
    try {
      final service = _attachmentService();
      final attachments = await service.list(transactionId);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(sheetContext.tr('Attached receipts'),
                  style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (attachments.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('No receipts attached.')),
              ...attachments.map((item) => ListTile(
                    leading: Icon(
                        (item['media_type'] as String).startsWith('image/')
                            ? Icons.image_outlined
                            : Icons.picture_as_pdf_outlined),
                    title: Text(
                        (item['media_type'] as String).startsWith('image/')
                            ? context.tr('Encrypted image receipt')
                            : context.tr('Encrypted PDF receipt')),
                    subtitle: Text(_formatCreatedAt(item['created_at'])),
                    trailing: IconButton(
                      tooltip: context.tr('Remove receipt'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await service.remove(item['id'] as String);
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                        if (mounted) _showAttachments(transactionId);
                      },
                    ),
                    onTap: () async {
                      final bytes = await service.read(
                          item['id'] as String, transactionId);
                      if (!sheetContext.mounted) return;
                      if ((item['media_type'] as String).startsWith('image/')) {
                        await showDialog<void>(
                          context: sheetContext,
                          builder: (ctx) => Dialog(
                              child: InteractiveViewer(
                                  child: Image.memory(bytes,
                                      fit: BoxFit.contain))),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(context.tr(
                                'PDF is encrypted at rest. A PDF viewer/export flow will be added separately.'))));
                      }
                    },
                  )),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not load receipts: $e')));
    }
  }

  Future<void> _showDetails(Map<String, Object?> row) async {
    final kind = row['kind'] as String;
    final date = TransactionTimestamp.parseForDeviceDisplay(
        row['occurred_at'] as String?);
    final account =
        _accounts[row['account_id']] ?? context.tr('Unknown account');
    final destination = _accounts[row['destination_account_id']];
    final category = _categories[row['category_id']];
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
          child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 8, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ctx.tr('Transaction details'),
                  style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 16),
              _detailLine(context.tr('Type'), kind.toUpperCase()),
              _detailLine(
                  'Amount', _money(row['amount_minor'], row['currency_code'])),
              _detailLine(
                'Date',
                date == null ? 'Unknown' : _formatDateTime(date),
              ),
              _detailLine(
                  context.tr(kind == 'transfer' ? 'From account' : 'Account'),
                  account),
              if (destination != null)
                _detailLine(context.tr('To account'), destination),
              if (category != null)
                _detailLine(context.tr('Category'), category),
              _detailLine(
                  context.tr('Note'),
                  (row['note'] as String?)?.trim().isNotEmpty == true
                      ? row['note'] as String
                      : context.tr('Not added')),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                    child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _addReceipt(row['id'] as String);
                        },
                        icon: const Icon(Icons.attach_file),
                        label: Text(ctx.tr('Attach receipt')))),
                const SizedBox(width: 8),
                Expanded(
                    child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showAttachments(row['id'] as String);
                        },
                        icon: const Icon(Icons.folder_open),
                        label: const Text('View receipts'))),
              ]),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                    child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _edit(row);
                        },
                        icon: const Icon(Icons.edit),
                        label: const Text('Edit details'))),
                const SizedBox(width: 10),
                Expanded(
                    child: FilledButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'))),
              ]),
            ]),
      )),
    );
  }

  Widget _detailLine(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 112,
              child: Text(label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant))),
          Expanded(
              child: Text(value,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );

  Future<void> _edit(Map<String, Object?> row) async {
    final scope = ProfileAccessScope.of(context);
    final pid = scope.databaseSession.activeProfileId;
    final db = scope.databaseSession.activeDatabaseHandle;
    if (pid == null || db == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unlock a profile before editing.')),
      );
      return;
    }

    final kind = row['kind'] as String;
    final currency = row['currency_code'] as String;
    final accountRows = await AccountRepository(pid, db).list();
    final eligibleAccounts = accountRows
        .where((a) => a['currency_code'] == currency && a['is_archived'] != 1)
        .toList();
    if (eligibleAccounts.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Add an active $currency account before editing.')),
        );
      }
      return;
    }
    final categoryRows = kind == 'transfer'
        ? <Map<String, Object?>>[]
        : await db.query(
            'categories',
            where: 'is_archived = 0 AND kind = ?',
            whereArgs: [kind],
            orderBy: 'name COLLATE NOCASE ASC',
          );

    final amount = TextEditingController(
      text: ((row['amount_minor'] as num).toInt() / 100).toStringAsFixed(2),
    );
    final note = TextEditingController(text: row['note'] as String? ?? '');
    var date = TransactionTimestamp.parseForDeviceDisplay(
          row['occurred_at'] as String?,
        ) ??
        DateTime.now();
    String accountId = eligibleAccounts.any((a) => a['id'] == row['account_id'])
        ? row['account_id'] as String
        : eligibleAccounts.first['id'] as String;
    final destinationChoices =
        eligibleAccounts.where((a) => a['id'] != accountId).toList();
    String? destinationAccountId = destinationChoices.any(
      (a) => a['id'] == row['destination_account_id'],
    )
        ? row['destination_account_id'] as String
        : (destinationChoices.isNotEmpty
            ? destinationChoices.first['id'] as String
            : null);
    String? categoryId = categoryRows.any((c) => c['id'] == row['category_id'])
        ? row['category_id'] as String?
        : null;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final destinations =
              eligibleAccounts.where((a) => a['id'] != accountId).toList();
          if (destinationAccountId == accountId ||
              !destinations.any((a) => a['id'] == destinationAccountId)) {
            destinationAccountId = destinations.isEmpty
                ? null
                : destinations.first['id'] as String;
          }
          return AlertDialog(
            title: const Text('Edit transaction'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: amount,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        InputDecoration(labelText: 'Amount ($currency)'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: accountId,
                    isExpanded: true,
                    decoration:
                        InputDecoration(labelText: context.tr('Account')),
                    items: [
                      for (final account in eligibleAccounts)
                        DropdownMenuItem(
                          value: account['id'] as String,
                          child: Text(account['name'] as String),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        update(() {
                          accountId = value;
                          if (destinationAccountId == accountId) {
                            destinationAccountId = null;
                          }
                        });
                      }
                    },
                  ),
                  if (kind == 'transfer') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: destinationAccountId,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Transfer to'),
                      items: [
                        for (final account in destinations)
                          DropdownMenuItem(
                            value: account['id'] as String,
                            child: Text(account['name'] as String),
                          ),
                      ],
                      onChanged: destinations.isEmpty
                          ? null
                          : (value) =>
                              update(() => destinationAccountId = value),
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: categoryId ?? 'none',
                      isExpanded: true,
                      decoration:
                          InputDecoration(labelText: context.tr('Category')),
                      items: [
                        const DropdownMenuItem(
                          value: 'none',
                          child: Text('No category'),
                        ),
                        for (final category in categoryRows)
                          DropdownMenuItem(
                            value: category['id'] as String,
                            child: Text(category['name'] as String),
                          ),
                      ],
                      onChanged: (value) => update(
                        () => categoryId = value == 'none' ? null : value,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Date'),
                    subtitle: Text(_formatDate(date)),
                    trailing: const Icon(Icons.calendar_month),
                    onTap: () async {
                      final selected = await showDatePicker(
                        context: ctx,
                        initialDate: date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (selected != null) {
                        try {
                          final combined =
                              TransactionTimestamp.combineLocalDateAndClock(
                            date: selected,
                            hour: date.hour,
                            minute: date.minute,
                            second: date.second,
                            millisecond: date.millisecond,
                            microsecond: date.microsecond,
                          );
                          update(() => date = combined);
                        } on ArgumentError {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'That local time does not exist on the selected date. Choose another date.',
                                ),
                              ),
                            );
                          }
                        }
                      }
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Time'),
                    subtitle: Text(
                      MaterialLocalizations.of(ctx).formatTimeOfDay(
                        TimeOfDay.fromDateTime(date),
                        alwaysUse24HourFormat:
                            MediaQuery.of(ctx).alwaysUse24HourFormat,
                      ),
                    ),
                    trailing: const Icon(Icons.schedule),
                    onTap: () async {
                      final selected = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.fromDateTime(date),
                      );
                      if (selected != null) {
                        try {
                          final combined =
                              TransactionTimestamp.combineLocalDateAndClock(
                            date: date,
                            hour: selected.hour,
                            minute: selected.minute,
                          );
                          update(() => date = combined);
                        } on ArgumentError {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'That local time does not exist on the selected date. Choose another time.',
                                ),
                              ),
                            );
                          }
                        }
                      }
                    },
                  ),
                  TextField(
                    controller: note,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Note'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Transaction type stays ${kind.toUpperCase()}. Account and category changes are validated before saving.',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save changes'),
              ),
            ],
          );
        },
      ),
    );

    if (result == true && mounted) {
      final minor = _parseMinor(amount.text);
      if (minor == null || minor <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Enter a valid positive amount with up to 2 decimals.'),
          ),
        );
      } else if (kind == 'transfer' && destinationAccountId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Choose a different destination account.')),
        );
      } else {
        try {
          await TransactionRepository(pid, db).updateFinancialDetails(
            id: row['id'] as String,
            amountMinor: minor,
            occurredAt: TransactionTimestamp.toUtcIso8601(date),
            note: note.text.trim().isEmpty ? null : note.text.trim(),
            accountId: accountId,
            destinationAccountId:
                kind == 'transfer' ? destinationAccountId : null,
            categoryId: kind == 'transfer' ? null : categoryId,
          );
          if (mounted) {
            setState(() => _loading = true);
            await _load();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Transaction updated.')),
              );
            }
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Could not update transaction: $e')),
            );
          }
        }
      }
    }
    amount.dispose();
    note.dispose();
  }

  void _toggleSelected(Map<String, Object?> row) {
    final id = row['id'] as String;
    setState(() {
      if (!_selectedIds.add(id)) _selectedIds.remove(id);
    });
  }

  void _selectVisible() {
    setState(() {
      final visibleIds = _visible.map((row) => row['id'] as String).toSet();
      if (visibleIds.isNotEmpty && visibleIds.every(_selectedIds.contains)) {
        _selectedIds.removeAll(visibleIds);
      } else {
        _selectedIds.addAll(visibleIds);
      }
    });
  }

  String _csvCell(Object? value) {
    final text = value?.toString() ?? '';
    return "\"${text.replaceAll('"', '""')}\"";
  }

  Future<void> _exportSelectedCsv() async {
    if (_selectedIds.isEmpty) return;
    final selected = _rows
        .where((row) => _selectedIds.contains(row['id'] as String))
        .toList();
    if (selected.isEmpty) return;
    final lines = <List<String>>[
      [
        'id',
        'type',
        'date_utc',
        'amount_minor',
        'currency',
        'account_id',
        'destination_account_id',
        'category_id',
        'note',
        'counterparty'
      ],
      for (final row in selected)
        [
          row['id']?.toString() ?? '',
          row['kind']?.toString() ?? '',
          row['occurred_at']?.toString() ?? '',
          row['amount_minor']?.toString() ?? '',
          row['currency_code']?.toString() ?? '',
          row['account_id']?.toString() ?? '',
          row['destination_account_id']?.toString() ?? '',
          row['category_id']?.toString() ?? '',
          row['note']?.toString() ?? '',
          row['counterparty_name']?.toString() ?? '',
        ],
    ];
    final csv = lines.map((line) => line.map(_csvCell).join(',')).join('\r\n');
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: context.tr('Export selected transactions'),
        fileName: 'my_money_manager_selected_transactions.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
        bytes: Uint8List.fromList(utf8.encode(csv)),
      );
      if (!mounted || path == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                '${selected.length} ${context.tr('transactions exported to CSV.')}')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${context.tr('CSV export failed:')} $error')),
        );
      }
    }
  }

  Future<void> _bulkAssignCategory() async {
    if (_selectedIds.isEmpty) return;
    final selected = _rows
        .where((row) => _selectedIds.contains(row['id'] as String))
        .toList();
    final kinds = selected.map((row) => row['kind'] as String).toSet();
    if (selected.isEmpty || kinds.length != 1 || kinds.single == 'transfer') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(context.tr(
          'Select income-only or expense-only transactions to assign one category.',
        ))),
      );
      return;
    }
    final scope = ProfileAccessScope.of(context);
    final pid = scope.databaseSession.activeProfileId;
    final db = scope.databaseSession.activeDatabaseHandle;
    if (pid == null || db == null) return;
    final categoryRows = await db.query(
      'categories',
      where: 'is_archived = 0 AND kind = ?',
      whereArgs: [kinds.single],
      orderBy: 'name COLLATE NOCASE ASC',
    );
    if (!mounted) return;
    if (categoryRows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('No active category is available.'))),
      );
      return;
    }
    String? categoryId;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(context.tr('Assign category to selected')),
          content: DropdownButtonFormField<String>(
            value: categoryId,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('Category')),
            items: [
              for (final category in categoryRows)
                DropdownMenuItem(
                  value: category['id'] as String,
                  child: Text(category['name'] as String),
                ),
            ],
            onChanged: (value) => update(() => categoryId = value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.tr('Cancel')),
            ),
            FilledButton(
              onPressed:
                  categoryId == null ? null : () => Navigator.pop(ctx, true),
              child: Text(context.tr('Apply')),
            ),
          ],
        ),
      ),
    );
    if (result != true || categoryId == null || !mounted) return;
    try {
      final changed = await TransactionRepository(pid, db).updateCategoryMany(
        ids: _selectedIds.toList(),
        categoryId: categoryId!,
      );
      if (!mounted) return;
      setState(() => _selectedIds.clear());
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('$changed ${context.tr('transactions updated.')}')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  '${context.tr('Category update failed. No selected transactions were changed.')} $error')),
        );
      }
    }
  }

  Future<void> _duplicate(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('Duplicate transaction?')),
        content: Text(context.tr(
          'A new transaction will be created with the same amount, date, account and category. Bank reference will not be copied.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('Duplicate')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (pid == null || db == null)
        throw StateError('Unlock a profile first.');
      final id =
          'txn_dup_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32).toRadixString(16)}';
      await TransactionRepository(pid, db).duplicate(
        originalId: row['id'] as String,
        newId: id,
      );
      if (!mounted) return;
      setState(() => _loading = true);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  context.tr('Transaction duplicated. Review the new entry.'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  '${context.tr('Could not duplicate transaction:')} $error')),
        );
      }
    }
  }

  Future<void> _bulkMoveToBin() async {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('Move selected transactions to Bin?')),
        content: Text(context.tr(
          'The selected transactions will be hidden from active history. This action is atomic. If one item is controlled by Ledger, none of the selected items will be moved.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('Move to Bin')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (pid == null || db == null)
        throw StateError('Unlock a profile first.');
      final moved = await TransactionRepository(pid, db)
          .softDeleteMany(_selectedIds.toList());
      try {
        await scope.notificationRuntime.refreshActiveProfile();
      } catch (_) {
        // History changes remain committed if notification refresh fails.
      }
      if (!mounted) return;
      setState(() => _selectedIds.clear());
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text('$moved ${context.tr('transactions moved to Bin.')}')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                '${context.tr('Bulk action failed. No selected transactions were moved.')} $error')),
      );
    }
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Move transaction to Bin?'),
              content: const Text(
                  'This hides the transaction from active history. It does not permanently erase the database record.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Move to Bin')),
              ],
            ));
    if (ok != true || !mounted) return;
    try {
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId!;
      final db = scope.databaseSession.activeDatabaseHandle!;
      await TransactionRepository(pid, db).softDelete(row['id'] as String);
      try {
        await scope.notificationRuntime.refreshActiveProfile();
      } catch (_) {
        // History changes remain committed if notification refresh fails.
      }
      await _load();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Transaction moved to Bin.')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not delete transaction: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visible;
    return Scaffold(
      appBar: AppBar(
          title: Text(_selectedIds.isEmpty
              ? context.tr('Transaction history')
              : '${_selectedIds.length} ${context.tr('selected')}'),
          actions: [
            if (_selectedIds.isNotEmpty) ...[
              IconButton(
                tooltip: context.tr('Select all visible'),
                onPressed: _selectVisible,
                icon: const Icon(Icons.select_all),
              ),
              IconButton(
                tooltip: context.tr('Assign category'),
                onPressed: _bulkAssignCategory,
                icon: const Icon(Icons.category_outlined),
              ),
              IconButton(
                tooltip: context.tr('Export selected CSV'),
                onPressed: _exportSelectedCsv,
                icon: const Icon(Icons.file_download_outlined),
              ),
              IconButton(
                tooltip: context.tr('Move selected to Bin'),
                onPressed: _bulkMoveToBin,
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
              IconButton(
                tooltip: context.tr('Clear selection'),
                onPressed: () => setState(() => _selectedIds.clear()),
                icon: const Icon(Icons.close),
              ),
            ],
            IconButton(
                tooltip: 'Bin / Trash',
                onPressed: () async {
                  await context.push('/transactions/bin');
                  if (mounted) {
                    setState(() => _loading = true);
                    await _load();
                  }
                },
                icon: const Icon(Icons.delete_outline)),
            IconButton(
                tooltip: 'Refresh',
                onPressed: () {
                  setState(() => _loading = true);
                  _load();
                },
                icon: const Icon(Icons.refresh)),
          ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/transaction/new/expense');
          if (mounted) {
            setState(() => _loading = true);
            await _load();
          }
        },
        icon: const Icon(Icons.add),
        label: Text(context.tr('Add')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.lock_outline, size: 38),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton(
                            onPressed: () {
                              setState(() => _loading = true);
                              _load();
                            },
                            child: Text(context.tr('Retry'))),
                      ])))
              : Column(children: [
                  if (_filterLoading)
                    const LinearProgressIndicator(minHeight: 2),
                  Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: TextField(
                        decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search),
                            hintText:
                                context.tr('Search note, account or category'),
                            border: const OutlineInputBorder()),
                        onChanged: (v) {
                          setState(() => _query = v);
                          _searchDebounce?.cancel();
                          _searchDebounce = Timer(
                            const Duration(milliseconds: 300),
                            _reloadForFilters,
                          );
                        },
                      )),
                  SizedBox(
                      height: 52,
                      child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          children: [
                            for (final entry in const [
                              ('all', 'All'),
                              ('income', 'Income'),
                              ('expense', 'Expense'),
                              ('transfer', 'Transfer')
                            ])
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  child: ChoiceChip(
                                    label: Text(context.tr(entry.$2)),
                                    selected: _kind == entry.$1,
                                    onSelected: (_) {
                                      setState(() => _kind = entry.$1);
                                      _reloadForFilters();
                                    },
                                  )),
                          ])),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Card(
                      child: ExpansionTile(
                        leading: const Icon(Icons.tune),
                        title: Text(context.tr('Advanced filters')),
                        trailing: TextButton(
                            onPressed: _clearFilters,
                            child: Text(context.tr('Clear'))),
                        childrenPadding:
                            const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          DropdownButtonFormField<String>(
                            value: _accountFilter,
                            decoration: InputDecoration(
                                labelText: context.tr('Account')),
                            items: [
                              DropdownMenuItem(
                                  value: 'all',
                                  child: Text(context.tr('All accounts'))),
                              ..._accounts.entries.map((e) => DropdownMenuItem(
                                  value: e.key, child: Text(e.value)))
                            ],
                            onChanged: (v) {
                              setState(() => _accountFilter = v ?? 'all');
                              _reloadForFilters();
                            },
                          ),
                          DropdownButtonFormField<String>(
                            value: _currencyFilter,
                            decoration: InputDecoration(
                                labelText: context.tr('Currency')),
                            items: [
                              DropdownMenuItem(
                                  value: 'all',
                                  child: Text(context.tr('All currencies'))),
                              for (final code in _currencies)
                                DropdownMenuItem(
                                    value: code, child: Text(code)),
                            ],
                            onChanged: (v) {
                              setState(() {
                                _currencyFilter = v ?? 'all';
                                if (_currencyFilter == 'all') {
                                  _minAmount = '';
                                  _maxAmount = '';
                                }
                              });
                              _reloadForFilters();
                            },
                          ),
                          DropdownButtonFormField<String>(
                            value: _categoryFilter,
                            decoration: InputDecoration(
                                labelText: context.tr('Category')),
                            items: [
                              DropdownMenuItem(
                                  value: 'all',
                                  child: Text(context.tr('All categories'))),
                              ..._categories.entries.map((e) =>
                                  DropdownMenuItem(
                                      value: e.key, child: Text(e.value)))
                            ],
                            onChanged: (v) {
                              setState(() => _categoryFilter = v ?? 'all');
                              _reloadForFilters();
                            },
                          ),
                          Row(children: [
                            Expanded(
                                child: OutlinedButton.icon(
                                    onPressed: () => _pickDate(from: true),
                                    icon: const Icon(Icons.calendar_today),
                                    label: Text(_fromDate == null
                                        ? context.tr('From date')
                                        : _formatDate(_fromDate!)))),
                            const SizedBox(width: 8),
                            Expanded(
                                child: OutlinedButton.icon(
                                    onPressed: () => _pickDate(from: false),
                                    icon: const Icon(Icons.event),
                                    label: Text(_toDate == null
                                        ? context.tr('To date')
                                        : _formatDate(_toDate!)))),
                          ]),
                          Row(children: [
                            Expanded(
                                child: TextFormField(
                              key: ValueKey('min-$_currencyFilter'),
                              initialValue: _minAmount,
                              enabled: _currencyFilter != 'all',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                  labelText: context.tr('Minimum amount'),
                                  suffixText: _currencyFilter == 'all'
                                      ? null
                                      : _currencyFilter),
                              onChanged: (v) {
                                setState(() => _minAmount = v);
                                _reloadForFilters();
                              },
                            )),
                            const SizedBox(width: 12),
                            Expanded(
                                child: TextFormField(
                              key: ValueKey('max-$_currencyFilter'),
                              initialValue: _maxAmount,
                              enabled: _currencyFilter != 'all',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                  labelText: context.tr('Maximum amount'),
                                  suffixText: _currencyFilter == 'all'
                                      ? null
                                      : _currencyFilter),
                              onChanged: (v) {
                                setState(() => _maxAmount = v);
                                _reloadForFilters();
                              },
                            )),
                          ]),
                          if (_currencyFilter == 'all')
                            Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                      context.tr(
                                          'Select one currency to filter by amount.'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                )),
                          if ((_minAmount.isNotEmpty &&
                                  _parseMinor(_minAmount) == null) ||
                              (_maxAmount.isNotEmpty &&
                                  _parseMinor(_maxAmount) == null))
                            const Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                    padding: EdgeInsets.only(top: 8),
                                    child: Text(
                                        'Enter valid amounts with up to 2 decimal places.',
                                        style: TextStyle(color: Colors.red)))),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                      child: Row(children: [
                        Text(
                            '${context.tr('Showing')} ${rows.length} ${context.tr('transactions')}',
                            style: Theme.of(context).textTheme.bodySmall),
                        const Spacer(),
                        Text(context.tr('Latest first'),
                            style: Theme.of(context).textTheme.bodySmall),
                      ])),
                  if (_hasOlder || _loadingOlder)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: OutlinedButton.icon(
                        onPressed: _loadingOlder ? null : _loadOlder,
                        icon: _loadingOlder
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.history),
                        label: Text(_loadingOlder
                            ? context.tr('Loading older transactions…')
                            : context.tr('Load older transactions')),
                      ),
                    ),
                  Expanded(
                      child: rows.isEmpty
                          ? Center(
                              child: Text(
                                  context.tr('No matching transactions yet.')))
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                              itemCount: rows.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (context, i) {
                                final r = rows[i];
                                final kind = r['kind'] as String;
                                final date =
                                    TransactionTimestamp.parseForDeviceDisplay(
                                        r['occurred_at'] as String?);
                                final account = _accounts[r['account_id']] ??
                                    context.tr('Unknown account');
                                final destination =
                                    _accounts[r['destination_account_id']];
                                final category = _categories[r['category_id']];
                                final note = (r['note'] as String?)?.trim();
                                final color = kind == 'income'
                                    ? Colors.green
                                    : kind == 'expense'
                                        ? Colors.red
                                        : Theme.of(context).colorScheme.primary;
                                final sign = kind == 'income'
                                    ? '+'
                                    : kind == 'expense'
                                        ? '−'
                                        : '';
                                final transactionId = r['id'] as String;
                                final isSelected =
                                    _selectedIds.contains(transactionId);
                                return Card(
                                    child: ListTile(
                                  selected: isSelected,
                                  onLongPress: () => _toggleSelected(r),
                                  onTap: () {
                                    if (_selectedIds.isNotEmpty) {
                                      _toggleSelected(r);
                                    } else {
                                      _showDetails(r);
                                    }
                                  },
                                  leading: _selectedIds.isNotEmpty
                                      ? Checkbox(
                                          value: isSelected,
                                          onChanged: (_) => _toggleSelected(r),
                                        )
                                      : CircleAvatar(
                                          child: Icon(
                                              kind == 'income'
                                                  ? Icons.south_west
                                                  : kind == 'expense'
                                                      ? Icons.north_east
                                                      : Icons.swap_horiz,
                                              color: color)),
                                  title: Text(
                                      (note?.isNotEmpty == true)
                                          ? note!
                                          : kind[0].toUpperCase() +
                                              kind.substring(1),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: Text(
                                      [
                                        if (date != null)
                                          '${_formatDate(date)} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat)}',
                                        if (category != null) category,
                                        if (kind == 'transfer')
                                          '$account → ${destination ?? context.tr('Unknown account')}'
                                        else
                                          account,
                                      ].join(' • '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis),
                                  trailing: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                            '$sign${_money(r['amount_minor'], r['currency_code'])}',
                                            style: TextStyle(
                                                color: color,
                                                fontWeight: FontWeight.w700)),
                                        PopupMenuButton<String>(
                                          padding: EdgeInsets.zero,
                                          onSelected: (value) {
                                            if (value == 'delete') _delete(r);
                                            if (value == 'duplicate')
                                              _duplicate(r);
                                          },
                                          itemBuilder: (_) => [
                                            PopupMenuItem(
                                              value: 'duplicate',
                                              child:
                                                  Text(context.tr('Duplicate')),
                                            ),
                                            PopupMenuItem(
                                              value: 'delete',
                                              child: Text(
                                                  context.tr('Move to Bin')),
                                            ),
                                          ],
                                          child: const Icon(Icons.more_horiz,
                                              size: 20),
                                        ),
                                      ]),
                                ));
                              },
                            )),
                ]),
    );
  }
}
