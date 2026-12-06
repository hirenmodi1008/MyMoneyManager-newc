import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/preferences/date_format_preferences.dart';
import '../../../core/profiles/profile_id.dart';
import '../data/ledger_repository.dart';
import '../../../core/localization/app_strings.dart';
import '../data/finance_repositories.dart';

class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key});
  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  bool _loading = true;
  String _datePattern = DateFormatPreferences.defaultPattern;
  String? _error;
  List<Map<String, Object?>> _parties = [];
  List<Map<String, Object?>> _entries = [];
  List<Map<String, Object?>> _settlements = [];
  List<Map<String, Object?>> _accounts = [];
  List<Map<String, Object?>> _partySummaries = [];
  String _search = '';
  String _entryFilter = 'all';
  LedgerRepository? _repo;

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
      final repo = LedgerRepository(pid, db);
      final parties = await repo.listParties();
      final entries = await repo.entries();
      final settlements = await repo.settlements();
      final accounts = await AccountRepository(pid, db).list();
      final partySummaries = await repo.partySummaries();
      if (!mounted) return;
      setState(() {
        _repo = repo;
        _parties = parties;
        _entries = entries;
        _settlements = settlements;
        _accounts = accounts;
        _partySummaries = partySummaries;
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
  }

  int? _minor(String s) {
    final v = s.trim().replaceAll(',', '');
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(v)) return null;
    final p = v.split('.');
    return (int.tryParse(p[0]) ?? -1) * 100 +
        (p.length == 1 ? 0 : int.parse(p[1].padRight(2, '0')));
  }

  String _money(int n) =>
      '₹${n ~/ 100}.${(n % 100).abs().toString().padLeft(2, '0')}';
  String _currencyMoney(String currency, int minor) =>
      '$currency ${_decimalAmount(minor)}';
  String _decimalAmount(int minor) {
    final absolute = minor.abs();
    final sign = minor < 0 ? '-' : '';
    return '$sign${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
  }

  bool _isOverdue(Map<String, Object?> entry, {DateTime? now}) {
    final dueValue = entry['due_date'] as String?;
    if (dueValue == null || dueValue.isEmpty) return false;
    final amount = (entry['amount_minor'] as num).toInt();
    final settled = (entry['settled_minor'] as num).toInt();
    if (amount - settled <= 0) return false;
    final due = DateTime.parse(dueValue).toLocal();
    final dueDay = DateTime(due.year, due.month, due.day);
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    return dueDay.isBefore(today);
  }

  String _entryDueLabel(Map<String, Object?> entry) {
    final dueValue = entry['due_date'] as String?;
    if (dueValue == null || dueValue.isEmpty) return '';
    final due = DateTime.parse(dueValue).toLocal();
    final label = 'Due ${DateFormat(_datePattern).format(due)}';
    return _isOverdue(entry) ? '$label • OVERDUE' : label;
  }

  Future<void> _addParty() async {
    final name = TextEditingController(), phone = TextEditingController();
    String type = 'person';
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                    title: const Text('Add person or company'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          controller: name,
                          decoration: const InputDecoration(labelText: 'Name')),
                      TextField(
                          controller: phone,
                          decoration: const InputDecoration(
                              labelText: 'Phone (optional)')),
                      DropdownButtonFormField<String>(
                          value: type,
                          decoration: const InputDecoration(labelText: 'Type'),
                          items: const [
                            DropdownMenuItem(
                                value: 'person', child: Text('Person')),
                            DropdownMenuItem(
                                value: 'company', child: Text('Company'))
                          ],
                          onChanged: (v) {
                            if (v != null) update(() => type = v);
                          })
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Save'))
                    ])));
    if (ok == true && mounted) {
      try {
        await _repo!.createParty(
            id: ProfileId.generate().value,
            name: name.text,
            type: type,
            phone: phone.text);
        await _refresh();
      } catch (e) {
        _message('$e');
      }
    }
    name.dispose();
    phone.dispose();
  }

  Future<void> _editParty(Map<String, Object?> party) async {
    final partyId = party['party_id'] as String;
    final current = _parties.firstWhere(
      (item) => item['id'] == partyId,
      orElse: () => <String, Object?>{},
    );
    if (current.isEmpty) {
      _message('Party details are not available. Refresh and try again.');
      return;
    }
    final name = TextEditingController(text: current['name'] as String? ?? '');
    final phone =
        TextEditingController(text: current['phone'] as String? ?? '');
    final note = TextEditingController(text: current['note'] as String? ?? '');
    var type = current['party_type'] as String? ?? 'person';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => AlertDialog(
          title: const Text('Edit person or company'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Name')),
                TextField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Phone (optional)')),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(value: 'person', child: Text('Person')),
                    DropdownMenuItem(value: 'company', child: Text('Company')),
                  ],
                  onChanged: (value) {
                    if (value != null) update(() => type = value);
                  },
                ),
                TextField(
                    controller: note,
                    maxLines: 3,
                    decoration:
                        const InputDecoration(labelText: 'Note (optional)')),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Save changes')),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      try {
        await _repo!.updateParty(
          id: partyId,
          name: name.text,
          type: type,
          phone: phone.text,
          note: note.text,
        );
        await _refresh();
        _message('Party details updated.');
      } catch (error) {
        _message('Could not update party: $error');
      }
    }
    name.dispose();
    phone.dispose();
    note.dispose();
  }

  Future<void> _archiveParty(Map<String, Object?> party) async {
    final partyId = party['party_id'] as String;
    final partyName = party['party_name'] as String;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Archive party?'),
        content: Text(
          'Archive $partyName? Its ledger entries and settlement history will be preserved. '
          'Parties with an outstanding balance cannot be archived.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Archive')),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      try {
        await _repo!.archiveParty(partyId);
        await _refresh();
        _message('Party archived. Its financial history was preserved.');
      } catch (error) {
        _message('Could not archive party: $error');
      }
    }
  }

  Future<void> _showArchivedParties() async {
    try {
      final archived = await _repo!.listArchivedParties();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Archived parties'),
          content: SizedBox(
            width: double.maxFinite,
            child: archived.isEmpty
                ? const Text('No archived parties.')
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: archived.length,
                    itemBuilder: (context, index) {
                      final party = archived[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(party['name'] as String),
                        subtitle: Text(party['party_type'] == 'company'
                            ? 'Company'
                            : 'Person'),
                        trailing: TextButton(
                          onPressed: () async {
                            try {
                              await _repo!.restoreParty(party['id'] as String);
                              if (!dialogContext.mounted) return;
                              Navigator.pop(dialogContext);
                              await _refresh();
                              _message('Party restored.');
                            } catch (error) {
                              _message('Could not restore party: $error');
                            }
                          },
                          child: const Text('Restore'),
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close')),
          ],
        ),
      );
    } catch (error) {
      _message('Could not load archived parties: $error');
    }
  }

  Future<void> _addEntry() async {
    if (_parties.isEmpty) {
      _message('Add a person or company first.');
      return;
    }
    final currencies = _accounts
        .where((account) => account['is_archived'] != 1)
        .map((account) => account['currency_code'] as String)
        .where((code) => RegExp(r'^[A-Z]{3}$').hasMatch(code))
        .toSet()
        .toList()
      ..sort();
    if (currencies.isEmpty) {
      _message('Add an active account before creating a ledger entry.');
      return;
    }
    final amount = TextEditingController();
    String party = _parties.first['id'] as String;
    String direction = 'receivable';
    String currency = currencies.contains('INR') ? 'INR' : currencies.first;
    DateTime date = DateTime.now();
    DateTime? dueDate;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('New ledger entry'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: party,
                  decoration: const InputDecoration(labelText: 'Party'),
                  items: [
                    for (final p in _parties)
                      DropdownMenuItem(
                        value: p['id'] as String,
                        child: Text(p['name'] as String),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) update(() => party = value);
                  },
                ),
                DropdownButtonFormField<String>(
                  value: direction,
                  decoration: const InputDecoration(labelText: 'Direction'),
                  items: const [
                    DropdownMenuItem(
                      value: 'receivable',
                      child: Text('They owe me (receivable)'),
                    ),
                    DropdownMenuItem(
                      value: 'payable',
                      child: Text('I owe them (payable)'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) update(() => direction = value);
                  },
                ),
                DropdownButtonFormField<String>(
                  value: currency,
                  decoration: const InputDecoration(labelText: 'Currency'),
                  items: [
                    for (final code in currencies)
                      DropdownMenuItem(value: code, child: Text(code)),
                  ],
                  onChanged: (value) {
                    if (value != null) update(() => currency = value);
                  },
                ),
                TextField(
                  controller: amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Amount ($currency)'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Entry date'),
                  subtitle: Text(DateFormat(_datePattern).format(date)),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) update(() => date = picked);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Due date (optional)'),
                  subtitle: Text(
                    dueDate == null
                        ? 'Not set'
                        : DateFormat(_datePattern).format(dueDate!),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (dueDate != null)
                        IconButton(
                          tooltip: 'Clear due date',
                          onPressed: () => update(() => dueDate = null),
                          icon: const Icon(Icons.clear),
                        ),
                      const Icon(Icons.event_available),
                    ],
                  ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: dueDate ?? date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) update(() => dueDate = picked);
                  },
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
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      final minor = _minor(amount.text);
      if (minor == null || minor <= 0) {
        _message('Enter a valid positive amount.');
      } else {
        try {
          await _repo!.addEntry(
            id: ProfileId.generate().value,
            partyId: party,
            direction: direction,
            amountMinor: minor,
            currencyCode: currency,
            entryDate: date,
            dueDate: dueDate,
          );
          await _refresh();
          await _refreshLedgerDueNotifications();
        } catch (error) {
          _message('$error');
        }
      }
    }
    amount.dispose();
  }

  Future<void> _settle(Map<String, Object?> row) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    final total = (row['amount_minor'] as num).toInt();
    final settled = (row['settled_minor'] as num).toInt();
    final currency = row['currency_code'] as String;
    final compatibleAccounts = _accounts
        .where((a) => a['currency_code'] == currency && a['is_archived'] != 1)
        .toList();
    if (compatibleAccounts.isEmpty) {
      _message(
          'Add an active $currency account before recording a settlement.');
      return;
    }
    String accountId = compatibleAccounts.first['id'] as String;
    DateTime occurredAt = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Record payment or receipt'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: accountId,
                  decoration:
                      const InputDecoration(labelText: 'Cash / Bank account'),
                  items: [
                    for (final account in compatibleAccounts)
                      DropdownMenuItem(
                        value: account['id'] as String,
                        child: Text(account['name'] as String),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) update(() => accountId = value);
                  },
                ),
                TextField(
                  controller: amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Amount ($currency)',
                    helperText:
                        'Outstanding: ${_currencyMoney(currency, total - settled)}',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Payment / receipt date'),
                  subtitle: Text(DateFormat(_datePattern).format(occurredAt)),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: () async {
                    final selected = await showDatePicker(
                      context: ctx,
                      initialDate: occurredAt,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (selected != null) {
                      update(() => occurredAt = DateTime(
                            selected.year,
                            selected.month,
                            selected.day,
                            occurredAt.hour,
                            occurredAt.minute,
                          ));
                    }
                  },
                ),
                TextField(
                  controller: note,
                  decoration:
                      const InputDecoration(labelText: 'Note (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Record')),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      final minor = _minor(amount.text);
      if (minor == null || minor <= 0) {
        _message('Enter a valid amount.');
      } else {
        try {
          await _repo!.settle(
            entryId: row['id'] as String,
            amountMinor: minor,
            accountId: accountId,
            occurredAt: occurredAt,
            note: note.text,
          );
          await _refresh();
          await _refreshLedgerDueNotifications();
        } catch (e) {
          _message('$e');
        }
      }
    }
    amount.dispose();
    note.dispose();
  }

  Future<void> _editSettlement(Map<String, Object?> item) async {
    if (item['is_reversed'] == 1) return;
    final amount = TextEditingController(
      text: (((item['amount_minor'] as num).toInt()) / 100).toStringAsFixed(2),
    );
    final note = TextEditingController(text: item['note'] as String? ?? '');
    DateTime occurredAt =
        DateTime.parse(item['occurred_at'] as String).toLocal();
    final currency = item['currency_code'] as String? ?? 'INR';
    final choices = _accounts
        .where((a) => a['currency_code'] == currency && a['is_archived'] != 1)
        .toList();
    if (choices.isEmpty) {
      _message(
          'Add an active $currency account before editing this settlement.');
      amount.dispose();
      note.dispose();
      return;
    }
    String accountId =
        item['account_id'] as String? ?? choices.first['id'] as String;
    if (!choices.any((a) => a['id'] == accountId))
      accountId = choices.first['id'] as String;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Edit payment / receipt'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                value: accountId,
                decoration:
                    const InputDecoration(labelText: 'Cash / Bank account'),
                items: [
                  for (final a in choices)
                    DropdownMenuItem(
                        value: a['id'] as String,
                        child: Text(a['name'] as String))
                ],
                onChanged: (v) {
                  if (v != null) update(() => accountId = v);
                },
              ),
              TextField(
                  controller: amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Amount ($currency)')),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Payment / receipt date'),
                subtitle: Text(DateFormat(_datePattern).format(occurredAt)),
                onTap: () async {
                  final d = await showDatePicker(
                      context: ctx,
                      initialDate: occurredAt,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100));
                  if (d != null)
                    update(() => occurredAt = DateTime(d.year, d.month, d.day,
                        occurredAt.hour, occurredAt.minute));
                },
              ),
              TextField(
                  controller: note,
                  decoration: const InputDecoration(labelText: 'Note')),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save changes')),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      final minor = _minor(amount.text);
      if (minor == null || minor <= 0) {
        _message('Enter a valid amount.');
      } else {
        try {
          await _repo!.editSettlement(
            settlementId: item['id'] as String,
            amountMinor: minor,
            accountId: accountId,
            occurredAt: occurredAt,
            note: note.text,
          );
          await _refresh();
          await _refreshLedgerDueNotifications();
        } catch (e) {
          _message('$e');
        }
      }
    }
    amount.dispose();
    note.dispose();
  }

  Future<void> _reverseSettlement(Map<String, Object?> item) async {
    if (item['is_reversed'] == 1) return;
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reverse payment / receipt?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text(
              'This keeps the original history and creates an opposite finance transaction to cancel its account effect.'),
          TextField(
              controller: reason,
              decoration:
                  const InputDecoration(labelText: 'Reason (optional)')),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reverse')),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        await _repo!.reverseSettlement(
          settlementId: item['id'] as String,
          reason: reason.text,
        );
        await _refresh();
        await _refreshLedgerDueNotifications();
      } catch (e) {
        _message('$e');
      }
    }
    reason.dispose();
  }

  String _csvCell(String value) {
    final trimmed = value.trimLeft();
    final safe = trimmed.isNotEmpty && RegExp(r'^[=+\-@\t\r]').hasMatch(trimmed)
        ? "'$value"
        : value;
    return '"${safe.replaceAll('"', '""')}"';
  }

  String _statementCsv(String partyName, List<Map<String, Object?>> rows) {
    final csvRows = <List<String>>[
      [
        'party_name',
        'date',
        'activity_type',
        'direction',
        'currency_code',
        'amount_minor',
        'amount',
        'running_balance_minor',
        'running_balance',
        'account',
        'note'
      ],
    ];
    for (final row in rows) {
      final amount = (row['amount_minor'] as num).toInt();
      final date = DateTime.parse(row['occurred_at'] as String).toLocal();
      final amountText =
          '${amount ~/ 100}.${(amount % 100).abs().toString().padLeft(2, '0')}';
      csvRows.add([
        _csvCell(partyName),
        _csvCell('${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}'),
        _csvCell(row['activity_type'] as String),
        _csvCell(row['direction'] as String),
        _csvCell(row['currency_code'] as String),
        amount.toString(),
        amountText,
        ((row['running_balance_minor'] as num?)?.toInt() ?? 0).toString(),
        _decimalAmount((row['running_balance_minor'] as num?)?.toInt() ?? 0),
        _csvCell(row['account_name'] as String? ?? ''),
        _csvCell(row['note'] as String? ?? ''),
      ]);
    }
    return csvRows.map((row) => row.join(',')).join('\r\n') + '\r\n';
  }

  Future<void> _exportStatementCsv({
    required String partyName,
    required List<Map<String, Object?>> rows,
    required DateTime? fromDate,
    required DateTime? throughDate,
  }) async {
    if (rows.isEmpty) return;
    final safeName = partyName
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final stamp = fromDate == null || throughDate == null
        ? 'all_time'
        : '${fromDate.year}${fromDate.month.toString().padLeft(2, '0')}${fromDate.day.toString().padLeft(2, '0')}_'
            '${throughDate.year}${throughDate.month.toString().padLeft(2, '0')}${throughDate.day.toString().padLeft(2, '0')}';
    final bytes = Uint8List.fromList([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode(_statementCsv(partyName, rows)),
    ]);
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export party ledger statement',
      fileName: 'ledger_${safeName.isEmpty ? 'party' : safeName}_$stamp.csv',
      type: FileType.custom,
      allowedExtensions: const ['csv'],
      bytes: bytes,
    );
    if (!mounted) return;
    _message(savedPath == null
        ? 'Statement export cancelled. No file was saved.'
        : 'Party ledger statement exported successfully.');
  }

  String _statementFilename({
    required String partyName,
    required DateTime? fromDate,
    required DateTime? throughDate,
    required String extension,
  }) {
    final safeName = partyName
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final stamp = fromDate == null || throughDate == null
        ? 'all_time'
        : '${fromDate.year}${fromDate.month.toString().padLeft(2, '0')}${fromDate.day.toString().padLeft(2, '0')}_'
            '${throughDate.year}${throughDate.month.toString().padLeft(2, '0')}${throughDate.day.toString().padLeft(2, '0')}';
    return 'ledger_${safeName.isEmpty ? 'party' : safeName}_$stamp.$extension';
  }

  // Render each page with Flutter's text engine before embedding it in PDF.
  // This preserves Gujarati shaping on the current supported Dart SDK range;
  // a raster page is visual output, not selectable/searchable PDF text.
  Future<Uint8List> _buildStatementPdf({
    required String partyName,
    required List<Map<String, Object?>> rows,
    required DateTime? fromDate,
    required DateTime? throughDate,
  }) async {
    const pageWidth = 595.0;
    const pageHeight = 842.0;
    const scale = 2.0;
    const tableX = 27.0;
    const columnWidths = <double>[60, 110, 72, 85, 90, 119];
    final period = fromDate == null || throughDate == null
        ? 'સમગ્ર સમયગાળો / All time'
        : '${fromDate.day}/${fromDate.month}/${fromDate.year}'
            ' થી ${throughDate.day}/${throughDate.month}/${throughDate.year}';
    final tableRows = <List<String>>[
      [
        'તારીખ / Date',
        'વિગત / Activity',
        'રકમ / Amount',
        'ખાતું / Account',
        'બાકી / Balance',
        'નોંધ / Note'
      ],
      for (final row in rows)
        [
          DateFormat(_datePattern).format(
            DateTime.parse(row['occurred_at'] as String).toLocal(),
          ),
          row['activity_type'] == 'entry'
              ? ((row['direction'] as String) == 'receivable'
                  ? 'લેવાના / Receivable'
                  : 'આપવાના / Payable')
              : ((row['direction'] as String) == 'receivable'
                  ? 'મળેલ / Received'
                  : 'ચૂકવેલ / Paid'),
          '${row['currency_code']} ${_decimalAmount((row['amount_minor'] as num).toInt())}',
          row['account_name'] as String? ?? '',
          '${row['currency_code']} ${_decimalAmount((row['running_balance_minor'] as num?)?.toInt() ?? 0)}',
          row['note'] as String? ?? '',
        ],
    ];

    TextPainter painterFor(String value, double width, double fontSize,
        {bool bold = false, int maxLines = 3}) {
      final painter = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontFamily: 'NotoSansGujarati',
            fontSize: fontSize,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            color: const Color(0xFF202124),
          ),
        ),
        textDirection: ui.TextDirection.ltr,
        maxLines: maxLines,
        ellipsis: '…',
      )..layout(maxWidth: width);
      return painter;
    }

    final pages = <Uint8List>[];
    var rowIndex = 1;
    var pageNumber = 1;
    while (rowIndex < tableRows.length) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.scale(scale, scale);
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, pageWidth, pageHeight),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );

      final titlePainter = painterFor(
        'લેજર સ્ટેટમેન્ટ / Ledger Statement',
        541,
        18,
        bold: true,
      );
      titlePainter.paint(canvas, const ui.Offset(27, 28));
      final partyPainter = painterFor(
        'વ્યક્તિ / કંપની: $partyName',
        541,
        12,
        bold: true,
      );
      partyPainter.paint(canvas, const ui.Offset(27, 62));
      final periodPainter = painterFor('સમયગાળો / Period: $period', 541, 9);
      final periodY = 62 + partyPainter.height + 6;
      periodPainter.paint(canvas, ui.Offset(27, periodY));

      var y = periodY + periodPainter.height + 14;
      final headerHeight = 34.0;
      var x = tableX;
      for (var column = 0; column < columnWidths.length; column++) {
        final width = columnWidths[column];
        canvas.drawRect(
          ui.Rect.fromLTWH(x, y, width, headerHeight),
          ui.Paint()..color = const ui.Color(0xFFE5E7EB),
        );
        canvas.drawRect(
          ui.Rect.fromLTWH(x, y, width, headerHeight),
          ui.Paint()
            ..color = const ui.Color(0xFF9CA3AF)
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = 0.5,
        );
        painterFor(tableRows.first[column], width - 8, 7.5, bold: true)
            .paint(canvas, ui.Offset(x + 4, y + 8));
        x += width;
      }
      y += headerHeight;

      while (rowIndex < tableRows.length) {
        final cells = <TextPainter>[
          for (var column = 0; column < columnWidths.length; column++)
            painterFor(
                tableRows[rowIndex][column], columnWidths[column] - 8, 7.2),
        ];
        final rowHeight = cells.map((painter) => painter.height).fold<double>(
                0, (current, height) => height > current ? height : current) +
            12;
        if (y + rowHeight > 790) break;

        x = tableX;
        for (var column = 0; column < columnWidths.length; column++) {
          final width = columnWidths[column];
          canvas.drawRect(
            ui.Rect.fromLTWH(x, y, width, rowHeight),
            ui.Paint()
              ..color = const ui.Color(0xFF9CA3AF)
              ..style = ui.PaintingStyle.stroke
              ..strokeWidth = 0.4,
          );
          cells[column].paint(canvas, ui.Offset(x + 4, y + 6));
          x += width;
        }
        y += rowHeight;
        rowIndex++;
      }

      painterFor('My Money Manager  •  Page $pageNumber', 541, 8)
          .paint(canvas, const ui.Offset(27, 810));
      final picture = recorder.endRecording();
      final image = await picture.toImage(
        (pageWidth * scale).round(),
        (pageHeight * scale).round(),
      );
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) {
        throw StateError('Could not render the ledger PDF page.');
      }
      pages.add(png.buffer.asUint8List());
      pageNumber++;
    }

    final document = pw.Document(
      title: 'Ledger statement - $partyName',
      author: 'My Money Manager',
      subject: 'Party ledger statement',
    );
    for (final page in pages) {
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (context) => pw.Image(
            pw.MemoryImage(page),
            width: PdfPageFormat.a4.width,
            height: PdfPageFormat.a4.height,
            fit: pw.BoxFit.fill,
          ),
        ),
      );
    }
    return Uint8List.fromList(await document.save());
  }

  Future<void> _exportStatementPdf({
    required String partyName,
    required List<Map<String, Object?>> rows,
    required DateTime? fromDate,
    required DateTime? throughDate,
  }) async {
    if (rows.isEmpty) return;
    final bytes = await _buildStatementPdf(
      partyName: partyName,
      rows: rows,
      fromDate: fromDate,
      throughDate: throughDate,
    );
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export party ledger statement as PDF',
      fileName: _statementFilename(
        partyName: partyName,
        fromDate: fromDate,
        throughDate: throughDate,
        extension: 'pdf',
      ),
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      bytes: bytes,
    );
    if (!mounted) return;
    _message(savedPath == null
        ? 'PDF export cancelled. No file was saved.'
        : 'Party ledger PDF exported successfully.');
  }

  Future<void> _shareStatementPdf({
    required String partyName,
    required List<Map<String, Object?>> rows,
    required DateTime? fromDate,
    required DateTime? throughDate,
  }) async {
    if (rows.isEmpty) return;
    final bytes = await _buildStatementPdf(
      partyName: partyName,
      rows: rows,
      fromDate: fromDate,
      throughDate: throughDate,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: _statementFilename(
        partyName: partyName,
        fromDate: fromDate,
        throughDate: throughDate,
        extension: 'pdf',
      ),
    );
  }

  List<Map<String, Object?>> _applyRunningBalances(
    List<Map<String, Object?>> statementRows,
    List<Map<String, Object?>> openingRows,
  ) {
    final balances = <String, int>{};
    for (final opening in openingRows) {
      final key = '${opening['currency_code']}::${opening['direction']}';
      balances[key] = (opening['opening_minor'] as num).toInt();
    }
    return statementRows.map((row) {
      final key = '${row['currency_code']}::${row['direction']}';
      final current = balances[key] ?? 0;
      final amount = (row['amount_minor'] as num).toInt();
      final next =
          current + (row['activity_type'] == 'entry' ? amount : -amount);
      balances[key] = next;
      return <String, Object?>{
        ...row,
        'running_balance_minor': next,
      };
    }).toList();
  }

  Future<void> _showStatement(Map<String, Object?> party) async {
    DateTime? fromDate;
    DateTime? throughDate;
    List<Map<String, Object?>>? rows;
    List<Map<String, Object?>> openingBalances = [];
    String? loadError;
    bool exporting = false;
    final partyId = party['party_id'] as String;
    final partyName = party['party_name'] as String;
    Future<void> load() async {
      try {
        final opening = await _repo!.partyOpeningBalances(
          partyId: partyId,
          fromDate: fromDate,
        );
        final activity = await _repo!.partyStatement(
          partyId: partyId,
          fromDate: fromDate,
          throughDate: throughDate,
        );
        openingBalances = opening;
        rows = _applyRunningBalances(activity, opening);
        loadError = null;
      } catch (error) {
        loadError = error.toString();
      }
    }

    await load();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => AlertDialog(
          title: Text('$partyName statement'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () async {
                        final range = await showDateRangePicker(
                          context: dialogContext,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                          initialDateRange: DateTimeRange(
                            start: fromDate ??
                                DateTime.now()
                                    .subtract(const Duration(days: 30)),
                            end: throughDate ?? DateTime.now(),
                          ),
                        );
                        if (range != null) {
                          update(() {
                            fromDate = range.start;
                            throughDate = range.end;
                          });
                          await load();
                          update(() {});
                        }
                      },
                      child: const Text('Choose date range'),
                    ),
                    TextButton(
                      onPressed: () async {
                        update(() {
                          fromDate = null;
                          throughDate = null;
                        });
                        await load();
                        update(() {});
                      },
                      child: const Text('All time'),
                    ),
                  ],
                ),
                if (fromDate != null && throughDate != null)
                  Text('${fromDate!.day}/${fromDate!.month}/${fromDate!.year}'
                      ' to ${throughDate!.day}/${throughDate!.month}/${throughDate!.year}'),
                if (fromDate != null && openingBalances.isNotEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Opening balance',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          for (final opening in openingBalances)
                            Text(
                              '${opening['currency_code']} • '
                              '${opening['direction'] == 'receivable' ? 'Receivable' : 'Payable'}: '
                              '${_money((opening['opening_minor'] as num).toInt())}',
                            ),
                        ],
                      ),
                    ),
                  ),
                if (loadError != null)
                  Text(loadError!, style: const TextStyle(color: Colors.red)),
                if (rows != null && rows!.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No activity in this period.'),
                  ),
                if (rows != null && rows!.isNotEmpty)
                  SizedBox(
                    height: 320,
                    child: ListView.builder(
                      itemCount: rows!.length,
                      itemBuilder: (context, index) {
                        final row = rows![index];
                        final isEntry = row['activity_type'] == 'entry';
                        final direction = row['direction'] as String;
                        final activity = isEntry
                            ? (direction == 'receivable'
                                ? 'Amount receivable'
                                : 'Amount payable')
                            : (direction == 'receivable' ? 'Received' : 'Paid');
                        final date =
                            DateTime.parse(row['occurred_at'] as String)
                                .toLocal();
                        final account = row['account_name'] as String?;
                        final note = row['note'] as String?;
                        return ListTile(
                          dense: true,
                          leading: Icon(isEntry
                              ? Icons.add_circle_outline
                              : Icons.payments_outlined),
                          title: Text(
                              '$activity • ${_currencyMoney(row['currency_code'] as String, (row['amount_minor'] as num).toInt())}'),
                          subtitle: Text(
                            '${date.day}/${date.month}/${date.year}'
                            ' • Remaining ${_currencyMoney(row['currency_code'] as String, (row['running_balance_minor'] as num).toInt())}'
                            '${account?.isNotEmpty == true ? ' • $account' : ''}'
                            '${note?.isNotEmpty == true ? ' • $note' : ''}',
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
            OutlinedButton.icon(
              onPressed: rows == null || rows!.isEmpty || exporting
                  ? null
                  : () async {
                      update(() => exporting = true);
                      try {
                        await _exportStatementCsv(
                          partyName: partyName,
                          rows: rows!,
                          fromDate: fromDate,
                          throughDate: throughDate,
                        );
                      } catch (error) {
                        if (mounted)
                          _message('Could not export statement: $error');
                      } finally {
                        update(() => exporting = false);
                      }
                    },
              icon: exporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined),
              label: Text(exporting ? 'Exporting' : 'Export CSV'),
            ),
            OutlinedButton.icon(
              onPressed: rows == null || rows!.isEmpty || exporting
                  ? null
                  : () async {
                      update(() => exporting = true);
                      try {
                        await _exportStatementPdf(
                          partyName: partyName,
                          rows: rows!,
                          fromDate: fromDate,
                          throughDate: throughDate,
                        );
                      } catch (error) {
                        if (mounted) _message('Could not export PDF: $error');
                      } finally {
                        update(() => exporting = false);
                      }
                    },
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Export PDF'),
            ),
            OutlinedButton.icon(
              onPressed: rows == null || rows!.isEmpty || exporting
                  ? null
                  : () async {
                      update(() => exporting = true);
                      try {
                        await _shareStatementPdf(
                          partyName: partyName,
                          rows: rows!,
                          fromDate: fromDate,
                          throughDate: throughDate,
                        );
                      } catch (error) {
                        if (mounted) _message('Could not share PDF: $error');
                      } finally {
                        update(() => exporting = false);
                      }
                    },
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share PDF'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showReconciliationAudit() async {
    try {
      final findings = await _repo!.reconciliationFindings();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Ledger reconciliation audit'),
          content: SizedBox(
            width: double.maxFinite,
            child: findings.isEmpty
                ? const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_outlined, size: 40),
                      SizedBox(height: 8),
                      Text('No inconsistencies detected.'),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${findings.length} finding(s) need review.'),
                      const SizedBox(height: 8),
                      const Text(
                        'This audit is read-only. No financial records were changed.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 360,
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: findings.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final finding = findings[index];
                            final amount =
                                (finding['amount_minor'] as num?)?.toInt();
                            final currency =
                                finding['currency_code'] as String? ?? '';
                            return ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.warning_amber_outlined,
                                color: Colors.orange,
                              ),
                              title: Text(
                                (finding['issue_code'] as String)
                                    .replaceAll('_', ' '),
                              ),
                              subtitle: Text(
                                '${finding['party_name'] ?? 'Unknown party'}'
                                ' • ${finding['settlement_id'] ?? finding['entry_id']}'
                                '${amount == null ? '' : ' • $currency ${_decimalAmount(amount)}'}',
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) _message('Could not run ledger audit: $error');
    }
  }

  Future<void> _showLedgerReports() async {
    try {
      final accountRows = await _repo!.accountSettlementSummaries();
      final partyRows = await _repo!.partySummaries();
      final agingRows = await _repo!.overdueEntryAging(asOf: DateTime.now());
      if (!mounted) return;
      var exporting = false;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, update) => AlertDialog(
            title: const Text('Customer / Supplier & Account Reports'),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Outstanding by party and currency',
                        style: Theme.of(context).textTheme.titleSmall),
                    if (partyRows.isEmpty)
                      const Text('No active party records.')
                    else
                      for (final row in partyRows)
                        if (row['currency_code'] != null)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '${row['party_name']} • ${row['currency_code']}',
                            ),
                            subtitle: Text(
                              'Receivable: ${_currencyMoney(row['currency_code'] as String, (row['receivable_outstanding_minor'] as num).toInt())}'
                              ' • Payable: ${_currencyMoney(row['currency_code'] as String, (row['payable_outstanding_minor'] as num).toInt())}',
                            ),
                          ),
                    const Divider(),
                    Text('Overdue aging by due date',
                        style: Theme.of(context).textTheme.titleSmall),
                    if (agingRows.isEmpty)
                      const Text(
                          'No overdue outstanding entries with a due date.')
                    else
                      for (final row in agingRows)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${row['party_name']} • ${row['currency_code']} • ${row['aging_bucket']} days',
                          ),
                          subtitle: Text(
                            '${row['direction'] == 'receivable' ? 'To collect' : 'To pay'}'
                            ': ${_currencyMoney(row['currency_code'] as String, (row['outstanding_minor'] as num).toInt())}'
                            ' • ${row['days_overdue']} day(s) overdue'
                            ' • Due ${DateFormat('dd/MM/yyyy').format(DateTime.parse(row['due_date'] as String).toLocal())}',
                          ),
                        ),
                    const Divider(),
                    Text('Settlements by account and currency',
                        style: Theme.of(context).textTheme.titleSmall),
                    if (accountRows.isEmpty)
                      const Text('No settlement activity.')
                    else
                      for (final row in accountRows)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${row['account_name'] ?? 'Unavailable account'}'
                            '${row['account_is_archived'] == 1 ? ' • Archived' : ''}'
                            ' • ${row['currency_code']}',
                          ),
                          subtitle: Text(
                            '${row['direction'] == 'receivable' ? 'Received' : 'Paid'}'
                            ': ${_currencyMoney(row['currency_code'] as String, (row['settled_minor'] as num).toInt())}'
                            ' • ${row['settlement_count']} settlement(s)',
                          ),
                        ),
                    const SizedBox(height: 8),
                    const Text(
                      'Outstanding is party-wise. Account totals show completed, non-reversed settlements only. Different currencies are never combined.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed:
                    exporting ? null : () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
              FilledButton.icon(
                onPressed: exporting ||
                        (partyRows.isEmpty &&
                            accountRows.isEmpty &&
                            agingRows.isEmpty)
                    ? null
                    : () async {
                        update(() => exporting = true);
                        try {
                          final csvRows = <List<String>>[
                            [
                              'record_type',
                              'party_or_account',
                              'currency_code',
                              'direction',
                              'receivable_outstanding_minor',
                              'payable_outstanding_minor',
                              'settled_minor',
                              'settlement_count',
                              'account_status',
                              'entry_id',
                              'due_date',
                              'days_overdue',
                              'aging_bucket',
                              'outstanding_minor'
                            ],
                            for (final row in agingRows)
                              [
                                'overdue_entry',
                                row['party_name'] as String,
                                row['currency_code'] as String,
                                row['direction'] as String,
                                '',
                                '',
                                '',
                                '',
                                '',
                                row['entry_id'] as String,
                                row['due_date'] as String,
                                (row['days_overdue'] as num).toInt().toString(),
                                row['aging_bucket'] as String,
                                (row['outstanding_minor'] as num)
                                    .toInt()
                                    .toString(),
                              ],
                            for (final row in partyRows)
                              if (row['currency_code'] != null)
                                [
                                  'party_outstanding',
                                  row['party_name'] as String,
                                  row['currency_code'] as String,
                                  '',
                                  (row['receivable_outstanding_minor'] as num)
                                      .toInt()
                                      .toString(),
                                  (row['payable_outstanding_minor'] as num)
                                      .toInt()
                                      .toString(),
                                  '',
                                  '',
                                  '',
                                ],
                            for (final row in accountRows)
                              [
                                'account_settlement',
                                row['account_name'] as String? ?? '',
                                row['currency_code'] as String,
                                row['direction'] as String,
                                '',
                                '',
                                (row['settled_minor'] as num)
                                    .toInt()
                                    .toString(),
                                (row['settlement_count'] as num)
                                    .toInt()
                                    .toString(),
                                row['account_is_archived'] == 1
                                    ? 'archived'
                                    : 'active',
                              ],
                          ];
                          String cell(String value) {
                            final trimmed = value.trimLeft();
                            final safe = trimmed.isNotEmpty &&
                                    RegExp(r'^[=+\-@\t\r]').hasMatch(trimmed)
                                ? "'$value"
                                : value;
                            return '"${safe.replaceAll('"', '""')}"';
                          }

                          final csv = csvRows
                                  .map((row) => row.map(cell).join(','))
                                  .join('\r\n') +
                              '\r\n';
                          final bytes = Uint8List.fromList([
                            0xEF,
                            0xBB,
                            0xBF,
                            ...utf8.encode(csv),
                          ]);
                          final saved = await FilePicker.platform.saveFile(
                            dialogTitle: 'Export ledger reports',
                            fileName:
                                'ledger_customer_supplier_account_report.csv',
                            type: FileType.custom,
                            allowedExtensions: const ['csv'],
                            bytes: bytes,
                          );
                          if (!mounted) return;
                          _message(saved == null
                              ? 'Report export cancelled.'
                              : 'Ledger report exported.');
                        } catch (error) {
                          if (mounted)
                            _message('Could not export ledger report: $error');
                        } finally {
                          update(() => exporting = false);
                        }
                      },
                icon: exporting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_outlined),
                label: Text(exporting ? 'Exporting' : 'Export CSV'),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) _message('Could not load ledger reports: $error');
    }
  }

  Future<void> _refreshLedgerDueNotifications() async {
    try {
      await ProfileAccessScope.of(context)
          .notificationRuntime
          .refreshActiveProfile();
    } catch (_) {
      if (mounted) {
        _message(
          'Ledger data was saved, but its reminder schedule could not be refreshed. It will be retried when notifications are reconciled.',
        );
      }
    }
  }

  void _message(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    final totals = <String, Map<String, int>>{};
    for (final entry in _entries) {
      final currency = entry['currency_code'] as String;
      final direction = entry['direction'] as String;
      final outstanding = (entry['amount_minor'] as num).toInt() -
          (entry['settled_minor'] as num).toInt();
      totals.putIfAbsent(currency, () => {'receivable': 0, 'payable': 0});
      totals[currency]![direction] =
          (totals[currency]![direction] ?? 0) + outstanding;
    }
    final query = _search.trim().toLowerCase();
    final visibleSummaries = _partySummaries.where((summary) {
      return query.isEmpty ||
          (summary['party_name'] as String).toLowerCase().contains(query);
    }).toList();
    final visibleEntries = _entries.where((entry) {
      final matchesSearch = query.isEmpty ||
          (entry['party_name'] as String).toLowerCase().contains(query) ||
          (entry['note'] as String? ?? '').toLowerCase().contains(query);
      final outstanding = (entry['amount_minor'] as num).toInt() -
          (entry['settled_minor'] as num).toInt();
      final matchesFilter = switch (_entryFilter) {
        'outstanding' => outstanding > 0,
        'overdue' => _isOverdue(entry),
        'settled' => outstanding == 0,
        _ => true,
      };
      return matchesSearch && matchesFilter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Person & Company Ledger')),
        actions: [
          IconButton(
            tooltip: 'Customer / Supplier & Account Reports',
            onPressed: _showLedgerReports,
            icon: const Icon(Icons.assessment_outlined),
          ),
          IconButton(
            tooltip: 'Ledger reconciliation audit',
            onPressed: _showReconciliationAudit,
            icon: const Icon(Icons.fact_check_outlined),
          ),
          IconButton(
            tooltip: context.tr('Archived parties'),
            onPressed: _showArchivedParties,
            icon: const Icon(Icons.archive_outlined),
          ),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'party',
            onPressed: _addParty,
            child: const Icon(Icons.person_add_alt_1),
          ),
          const SizedBox(height: 8),
          FloatingActionButton.extended(
            heroTag: 'ledgerEntry',
            onPressed: _addEntry,
            icon: const Icon(Icons.add),
            label: Text(context.tr('New entry')),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
                    children: [
                      TextField(
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          labelText:
                              context.tr('Search person, company or note'),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) => setState(() => _search = value),
                      ),
                      if (totals.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        for (final total in totals.entries)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(total.key,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall),
                                  Text(
                                      '${context.tr('They owe me:')} ${_currencyMoney(total.key, total.value['receivable']!)}'),
                                  Text(
                                      '${context.tr('I owe:')} ${_currencyMoney(total.key, total.value['payable']!)}'),
                                ],
                              ),
                            ),
                          ),
                      ],
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                        child: Text(context.tr('Party-wise summary'),
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      if (visibleSummaries.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(context.tr('No matching party summary.')),
                        ),
                      for (final summary in visibleSummaries)
                        Card(
                          child: ListTile(
                            onTap: () => _showStatement(summary),
                            leading: const CircleAvatar(
                              child: Icon(Icons.people_alt_outlined),
                            ),
                            title: Text(summary['party_name'] as String),
                            subtitle: Text(
                              '${summary['currency_code'] ?? 'No entries'}'
                              ' • ${summary['entry_count']} entries'
                              ' • To receive ${_currencyMoney(summary['currency_code'] as String, (summary['receivable_outstanding_minor'] as num).toInt())}'
                              ' • To pay ${_currencyMoney(summary['currency_code'] as String, (summary['payable_outstanding_minor'] as num).toInt())}'
                              ' • Received ${_currencyMoney(summary['currency_code'] as String, (summary['received_minor'] as num).toInt())}'
                              ' • Paid ${_currencyMoney(summary['currency_code'] as String, (summary['paid_minor'] as num).toInt())}',
                            ),
                            trailing: PopupMenuButton<String>(
                              tooltip: 'Party actions',
                              onSelected: (action) {
                                if (action == 'edit') _editParty(summary);
                                if (action == 'archive') _archiveParty(summary);
                              },
                              itemBuilder: (context) => const [
                                PopupMenuItem(
                                    value: 'edit', child: Text('Edit details')),
                                PopupMenuItem(
                                    value: 'archive', child: Text('Archive')),
                              ],
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                        child: Text(context.tr('Ledger entries'),
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final filter in const [
                            ('All', 'all'),
                            ('Outstanding', 'outstanding'),
                            ('Overdue', 'overdue'),
                            ('Settled', 'settled'),
                          ])
                            ChoiceChip(
                              label: Text(context.tr(filter.$1)),
                              selected: _entryFilter == filter.$2,
                              onSelected: (_) =>
                                  setState(() => _entryFilter = filter.$2),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (visibleEntries.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child:
                              Text(context.tr('No matching ledger entries.')),
                        ),
                      for (final entry in visibleEntries)
                        Builder(
                          builder: (context) {
                            final total =
                                (entry['amount_minor'] as num).toInt();
                            final settled =
                                (entry['settled_minor'] as num).toInt();
                            final left = total - settled;
                            final receivable =
                                entry['direction'] == 'receivable';
                            final history = _settlements
                                .where(
                                    (item) => item['entry_id'] == entry['id'])
                                .toList()
                              ..sort((a, b) => (b['occurred_at'] as String)
                                  .compareTo(a['occurred_at'] as String));
                            final activeHistory = history
                                .where((item) => item['is_reversed'] != 1)
                                .toList();
                            final settlementTotal = activeHistory.fold<int>(
                              0,
                              (sum, item) =>
                                  sum + (item['amount_minor'] as num).toInt(),
                            );
                            return Card(
                              child: ExpansionTile(
                                leading: CircleAvatar(
                                  child: Icon(receivable
                                      ? Icons.call_received
                                      : Icons.call_made),
                                ),
                                title: Text(entry['party_name'] as String),
                                subtitle: Text(
                                  '${receivable ? 'Receivable' : 'Payable'}'
                                  ' • ${_currencyMoney(entry['currency_code'] as String, settled)} settled of ${_currencyMoney(entry['currency_code'] as String, total)}'
                                  ' • ${activeHistory.length} active payment(s)'
                                  '${_entryDueLabel(entry).isEmpty ? '' : ' • ${_entryDueLabel(entry)}'}',
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                        _currencyMoney(
                                            entry['currency_code'] as String,
                                            left),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold)),
                                    if (left > 0)
                                      TextButton(
                                        onPressed: () => _settle(entry),
                                        child: Text(context.tr('Settle')),
                                      ),
                                  ],
                                ),
                                children: [
                                  if (history.isNotEmpty)
                                    ListTile(
                                      dense: true,
                                      title: Text(context.tr(
                                          'Total recorded payments / receipts')),
                                      trailing: Text(
                                        _currencyMoney(
                                            entry['currency_code'] as String? ??
                                                'INR',
                                            settlementTotal),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  if (history.isEmpty)
                                    ListTile(
                                      dense: true,
                                      title: Text(context
                                          .tr('No settlement history yet')),
                                    ),
                                  for (final item in history)
                                    ListTile(
                                      dense: true,
                                      leading: Icon(item['is_reversed'] == 1
                                          ? Icons.undo
                                          : Icons.receipt_long_outlined),
                                      title: Text(
                                        '${_currencyMoney(item['currency_code'] as String? ?? 'INR', (item['amount_minor'] as num).toInt())}'
                                        '${item['is_reversed'] == 1 ? ' • REVERSED' : ''}',
                                      ),
                                      subtitle: Text(
                                        '${DateTime.parse(item['occurred_at'] as String).toLocal()}'
                                        '${(item['account_name'] as String?)?.isNotEmpty == true ? ' • ${item['account_name']}' : ''}'
                                        '${(item['note'] as String?)?.isNotEmpty == true ? ' • ${item['note']}' : ''}'
                                        '${(item['reversal_note'] as String?)?.isNotEmpty == true ? ' • Reversal: ${item['reversal_note']}' : ''}',
                                      ),
                                      trailing: item['is_reversed'] == 1
                                          ? null
                                          : PopupMenuButton<String>(
                                              onSelected: (action) {
                                                if (action == 'edit')
                                                  _editSettlement(item);
                                                if (action == 'reverse')
                                                  _reverseSettlement(item);
                                              },
                                              itemBuilder: (_) => const [
                                                PopupMenuItem(
                                                    value: 'edit',
                                                    child: Text('Edit')),
                                                PopupMenuItem(
                                                    value: 'reverse',
                                                    child: Text('Reverse')),
                                              ],
                                            ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
    );
  }
}
