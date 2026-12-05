import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/profiles/profile_access_scope.dart';
import '../data/bank_sms_parser.dart';
import '../data/finance_repositories.dart';

class _SkippedSms {
  const _SkippedSms(this.raw, this.reasonCode);
  final String raw;
  final String reasonCode;
}

class _SmsReviewItem {
  _SmsReviewItem({
    required this.candidate,
    required this.raw,
    required this.duplicateReason,
    required this.accountId,
    required this.localDateTime,
    required this.amountMinor,
    required this.kind,
    this.merchant,
    this.reference,
    this.categoryId,
    this.include = true,
  });

  final BankSmsCandidate candidate;
  final String raw;
  int? amountMinor;
  String kind;
  String? merchant;
  String? reference;
  final String? duplicateReason;
  String? accountId;
  String? categoryId;
  DateTime localDateTime;
  bool include;
}

class BankSmsImportScreen extends StatefulWidget {
  const BankSmsImportScreen({super.key});

  @override
  State<BankSmsImportScreen> createState() => _BankSmsImportScreenState();
}

class _BankSmsImportScreenState extends State<BankSmsImportScreen> {
  static const int _maxMessages = 50;

  final _messages = TextEditingController();
  final _parser = const BankSmsParser();
  List<Map<String, Object?>> _accounts = [];
  List<Map<String, Object?>> _categories = [];
  List<_SmsReviewItem> _items = [];
  List<_SkippedSms> _invalidMessages = [];
  List<Map<String, Object?>> _history = [];
  bool _loading = true;
  bool _loadStarted = false;
  bool _saving = false;
  String? _loadError;
  String? _status;
  String? _error;
  int _invalidCount = 0;
  int _duplicateCount = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading && !_loadStarted && _loadError == null) {
      _loadStarted = true;
      _loadReferenceData();
    }
  }

  Future<void> _loadReferenceData() async {
    try {
      final scope = ProfileAccessScope.of(context);
      final profileId = scope.databaseSession.activeProfileId;
      final database = scope.databaseSession.activeDatabaseHandle;
      if (profileId == null || database == null) {
        throw StateError('Unlock a profile before importing bank SMS.');
      }
      final accounts = await AccountRepository(profileId, database).list();
      final categories =
          await CategoryRepository(profileId, database).listAll();
      final history = await BankSmsImportHistoryRepository(profileId, database)
          .list(limit: 10);
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _categories = categories;
        _history = history;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _messages.dispose();
    super.dispose();
  }

  String _accountLabel(Map<String, Object?> account) {
    final suffix = account['account_last4'];
    return '${account['name']}'
        '${suffix == null ? '' : ' •••• $suffix'}'
        ' (${account['currency_code']})';
  }

  String _rejectionLabel(String code) {
    switch (code) {
      case 'message_too_long':
        return context.tr('Message exceeds the 5,000 character limit');
      case 'non_transaction_or_unsettled':
        return context.tr('OTP, balance, due, failed or reversed message');
      case 'ambiguous_transaction_direction':
        return context.tr('Transaction direction is unclear');
      case 'transaction_amount_not_found':
        return context.tr('Transaction amount was not found');
      case 'invalid_transaction_amount':
        return context.tr('Transaction amount is invalid');
      case 'empty_message':
        return context.tr('Message is empty');
      default:
        return context.tr('Message format is not recognized');
    }
  }

  Future<void> _pasteFromClipboard() async {
    if (_saving) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      if (mounted)
        setState(() => _error = 'Clipboard does not contain SMS text.');
      return;
    }
    if (mounted) {
      setState(() {
        _messages.text = text;
        _error = null;
        _status =
            'Clipboard text pasted. Review it before detecting transactions.';
      });
    }
  }

  Future<void> _parseBatch() async {
    if (_loading || _saving) return;
    final blocks = _messages.text
        .split(RegExp(r'\r?\n\s*\r?\n'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    if (blocks.isEmpty) {
      setState(() => _error =
          'Paste one or more SMS messages, separated by a blank line.');
      return;
    }
    if (blocks.length > _maxMessages) {
      setState(() =>
          _error = 'A batch can contain at most $_maxMessages SMS messages.');
      return;
    }

    final scope = ProfileAccessScope.of(context);
    final database = scope.databaseSession.activeDatabaseHandle!;
    final items = <_SmsReviewItem>[];
    final seenReferences = <String>{};
    final seenMessages = <String>{};
    var invalid = 0;
    var duplicates = 0;
    final invalidMessages = <_SkippedSms>[];

    for (final raw in blocks) {
      if (raw.length > 5000) {
        invalid++;
        invalidMessages.add(_SkippedSms(raw, 'message_too_long'));
        continue;
      }
      final parseResult = _parser.parseDetailed(raw);
      final candidate = parseResult.candidate;
      if (candidate == null) {
        invalid++;
        invalidMessages.add(_SkippedSms(
          raw,
          parseResult.rejectionCode ?? 'unrecognized_message',
        ));
        continue;
      }

      String? duplicateReason;
      final reference = candidate.reference?.trim().toUpperCase();
      final messageFingerprint =
          raw.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
      if (reference != null && reference.isNotEmpty) {
        if (seenReferences.contains(reference)) {
          duplicateReason =
              context.tr('Repeated reference in this pasted batch');
        } else {
          seenReferences.add(reference);
          final existing = await database.rawQuery('''
            SELECT id FROM money_transactions
            WHERE is_deleted = 0
              AND UPPER(TRIM(reference_code)) = UPPER(?)
            LIMIT 1
          ''', [reference]);
          if (existing.isNotEmpty) {
            duplicateReason = context
                .tr('This bank reference already exists in your transactions');
          }
        }
      }
      if (duplicateReason == null &&
          seenMessages.contains(messageFingerprint)) {
        duplicateReason =
            context.tr('Repeated identical SMS in this pasted batch');
      }
      seenMessages.add(messageFingerprint);
      if (duplicateReason != null) duplicates++;

      String? suggestedAccountId;
      final suffix = candidate.accountSuffix;
      if (suffix != null) {
        final matches = _accounts
            .where(
              (account) => account['account_last4'] == suffix,
            )
            .toList();
        if (matches.length == 1) {
          suggestedAccountId = matches.single['id'] as String;
        }
      }
      items.add(_SmsReviewItem(
        candidate: candidate,
        raw: raw,
        duplicateReason: duplicateReason,
        accountId: suggestedAccountId,
        localDateTime: candidate.suggestedLocalDateTime ?? DateTime.now(),
        amountMinor: candidate.amountMinor,
        kind: candidate.kind,
        merchant: candidate.merchant,
        reference: candidate.reference,
        include: duplicateReason == null,
      ));
    }

    if (!mounted) return;
    setState(() {
      _items = items;
      _invalidMessages = invalidMessages;
      _invalidCount = invalid;
      _duplicateCount = duplicates;
      _error = null;
      _status = null;
    });
  }

  Future<void> _editDateTime(_SmsReviewItem item) async {
    if (_saving || item.duplicateReason != null) return;
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: item.localDateTime,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (selectedDate == null || !mounted) return;
    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(item.localDateTime),
    );
    if (selectedTime == null || !mounted) return;
    setState(() {
      item.localDateTime = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
        selectedTime.hour,
        selectedTime.minute,
      );
    });
  }

  String _money(int minor) {
    final whole = minor ~/ 100;
    final fraction = (minor % 100).toString().padLeft(2, '0');
    return '₹$whole.$fraction';
  }

  String _newId() =>
      'sms_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32).toRadixString(16)}';

  Future<void> _saveBatch() async {
    final selected = _items
        .where((item) => item.include && item.duplicateReason == null)
        .toList();
    if (selected.isEmpty) {
      setState(() => _error = 'Select at least one valid transaction to save.');
      return;
    }
    for (final item in selected) {
      if (item.amountMinor == null || item.amountMinor! <= 0) {
        setState(() => _error =
            'Enter a valid amount greater than zero for every selected SMS.');
        return;
      }
      if (item.reference?.trim().isNotEmpty == true &&
          _items
              .where((other) =>
                  other != item &&
                  other.include &&
                  other.duplicateReason == null &&
                  other.reference?.trim().toUpperCase() ==
                      item.reference!.trim().toUpperCase())
              .isNotEmpty) {
        setState(() => _error =
            'Each selected transaction must have a unique bank reference.');
        return;
      }
      if (item.accountId == null ||
          !_accounts.any((account) => account['id'] == item.accountId)) {
        setState(() => _error = 'Choose an account for every selected SMS.');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
      _status = null;
    });

    final scope = ProfileAccessScope.of(context);
    final profileId = scope.databaseSession.activeProfileId!;
    final database = scope.databaseSession.activeDatabaseHandle!;
    final batchId = _newId();
    var batchCommitted = false;
    try {
      final accountById = {
        for (final account in _accounts) account['id'] as String: account,
      };
      final transactions = <MoneyTransactionRecord>[];
      for (final item in selected) {
        final candidate = item.candidate;
        final account = accountById[item.accountId]!;
        final noteParts = <String>[
          if (item.merchant?.trim().isNotEmpty == true) item.merchant!.trim(),
          'Imported from bank SMS, reviewed by user',
        ];
        transactions.add(MoneyTransactionRecord(
          id: _newId(),
          kind: item.kind,
          amountMinor: item.amountMinor!,
          occurredAt: item.localDateTime.toUtc().toIso8601String(),
          accountId: item.accountId!,
          currencyCode: account['currency_code'] as String? ?? 'INR',
          categoryId: item.categoryId,
          note: noteParts.join(' | '),
          counterpartyName: item.merchant?.trim().isEmpty == true
              ? null
              : item.merchant?.trim(),
          referenceCode: item.reference?.trim().isEmpty == true
              ? null
              : item.reference?.trim(),
        ));
      }

      await TransactionRepository(profileId, database).createMany(
        transactions,
        importSummary: {
          'batch_id': batchId,
          'detected_count': _items.length,
          'imported_count': transactions.length,
          'duplicate_count': _duplicateCount,
          'invalid_count': _invalidCount,
          'unselected_count': _items
              .where((item) => !item.include && item.duplicateReason == null)
              .length,
        },
      );
      batchCommitted = true;
      try {
        await scope.notificationRuntime.refreshActiveProfile();
      } catch (_) {
        // The reviewed import remains committed if notification refresh fails.
      }
      final history = await BankSmsImportHistoryRepository(
        profileId,
        database,
      ).list(limit: 10);
      if (!mounted) return;
      setState(() {
        _history = history;
        _status = '${transactions.length} transactions saved together. '
            'Invalid messages: $_invalidCount. Duplicates skipped: $_duplicateCount.';
        _items = [];
        _invalidMessages = [];
        _messages.clear();
      });
    } catch (_) {
      if (!batchCommitted) {
        // The transaction batch has rolled back. Record only safe counts and a
        // generic failure code separately, never SMS or financial details.
        try {
          await BankSmsImportHistoryRepository(profileId, database)
              .recordFailure(
            batchId: batchId,
            detectedCount: _items.length,
            selectedCount: selected.length,
            duplicateCount: _duplicateCount,
            invalidCount: _invalidCount,
          );
          _history = await BankSmsImportHistoryRepository(profileId, database)
              .list(limit: 10);
        } catch (_) {
          // Preserve the original import failure if history recording also fails.
        }
      }
      if (!mounted) return;
      setState(() {
        _error = batchCommitted
            ? 'Transactions were saved, but import history could not refresh.'
            : 'Nothing from this batch was saved. Please review the selected rows and try again.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildImportHistory() {
    if (_history.isEmpty) {
      return Text(context.tr('No SMS import attempts yet.'));
    }
    return Column(
      children: _history.map((row) {
        Map<String, Object?> summary = {};
        final raw = row['details_json'] as String?;
        if (raw != null) {
          try {
            summary = Map<String, Object?>.from(jsonDecode(raw) as Map);
          } catch (_) {
            summary = {};
          }
        }
        final date = DateTime.tryParse(row['occurred_at'] as String? ?? '');
        final failed = row['action'] == 'failed';
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading:
              Icon(failed ? Icons.error_outline : Icons.check_circle_outline),
          title: Text('${failed ? 'Failed import' : 'Successful import'} • '
              '${date == null ? 'SMS import batch' : date.toLocal()}'),
          subtitle: Text(failed
              ? 'No transactions saved • Selected: ${summary['selected_count'] ?? 0} • Detected: ${summary['detected_count'] ?? 0}'
              : 'Saved: ${summary['imported_count'] ?? 0} • '
                  'Duplicates: ${summary['duplicate_count'] ?? 0} • '
                  'Invalid: ${summary['invalid_count'] ?? 0} • '
                  'Not selected: ${summary['unselected_count'] ?? 0}'),
        );
      }).toList(),
    );
  }

  Widget _buildReviewCard(_SmsReviewItem item, int index) {
    final candidate = item.candidate;
    final duplicate = item.duplicateReason != null;
    final accountOptions = _accounts;
    final categoryOptions = _categories
        .where((category) =>
            category['kind'] == item.kind && category['is_archived'] != 1)
        .toList();

    return Card(
      key: ValueKey('sms-review-$index'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.kind.toUpperCase()} • ${item.amountMinor == null ? context.tr('Invalid amount') : _money(item.amountMinor!)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (duplicate)
                  Chip(label: Text(context.tr('Duplicate')))
                else
                  Checkbox(
                    value: item.include,
                    onChanged: _saving
                        ? null
                        : (value) =>
                            setState(() => item.include = value ?? false),
                  ),
              ],
            ),
            if (duplicate)
              Text(item.duplicateReason!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            TextFormField(
              key: ValueKey('sms-amount-$index'),
              initialValue: item.amountMinor == null
                  ? ''
                  : '${item.amountMinor! ~/ 100}.${(item.amountMinor! % 100).toString().padLeft(2, '0')}',
              enabled: !duplicate && !_saving,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                  labelText: context.tr('Amount (₹)'),
                  border: const OutlineInputBorder()),
              onChanged: (value) {
                final parsed = double.tryParse(value.trim());
                setState(() => item.amountMinor = parsed == null ||
                        !parsed.isFinite ||
                        parsed <= 0 ||
                        parsed > 45035996273704.95
                    ? null
                    : (parsed * 100).round());
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: item.kind,
              decoration: InputDecoration(
                  labelText: context.tr('Transaction type'),
                  border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'expense', child: Text('Expense')),
                DropdownMenuItem(value: 'income', child: Text('Income')),
              ],
              onChanged: duplicate || _saving
                  ? null
                  : (value) => setState(() {
                        if (value == null) return;
                        item.kind = value;
                        item.categoryId = null;
                      }),
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: ValueKey('sms-merchant-$index'),
              initialValue: item.merchant ?? '',
              enabled: !duplicate && !_saving,
              decoration: InputDecoration(
                  labelText: context.tr('Merchant / counterparty (optional)'),
                  border: const OutlineInputBorder()),
              onChanged: (value) => item.merchant = value,
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: ValueKey('sms-reference-$index'),
              initialValue: item.reference ?? '',
              enabled: !duplicate && !_saving,
              decoration: InputDecoration(
                  labelText: context.tr('Bank reference (optional)'),
                  border: const OutlineInputBorder()),
              onChanged: (value) => item.reference = value,
            ),
            if (candidate.accountSuffix != null)
              Text('SMS account suffix: ${candidate.accountSuffix}'),
            Text(candidate.suggestedLocalDateTime == null
                ? 'Date/time was not detected. Please set or verify it.'
                : 'Detected date/time suggestion: ${candidate.suggestedLocalDateTime}'),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed:
                    duplicate || _saving ? null : () => _editDateTime(item),
                icon: const Icon(Icons.event),
                label: Text(
                    '${context.tr('Transaction date & time')}: ${item.localDateTime.toLocal()}'),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: item.accountId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: context.tr('Account'),
                helperText: context.tr('Confirm bank account for this SMS.'),
                border: const OutlineInputBorder(),
              ),
              items: accountOptions
                  .map((account) => DropdownMenuItem(
                        value: account['id'] as String,
                        child: Text(_accountLabel(account),
                            overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: duplicate || _saving
                  ? null
                  : (value) => setState(() => item.accountId = value),
            ),
            if (categoryOptions.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: item.categoryId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.tr('Category (optional)'),
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem<String>(
                    value: null,
                    child: Text(context.tr('No category')),
                  ),
                  ...categoryOptions.map((category) => DropdownMenuItem(
                        value: category['id'] as String,
                        child: Text(category['name'] as String),
                      )),
                ],
                onChanged: duplicate || _saving
                    ? null
                    : (value) => setState(() => item.categoryId = value),
              ),
            ],
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(context.tr('Original SMS')),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(item.raw),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _items
        .where((item) => item.include && item.duplicateReason == null)
        .length;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Bulk bank SMS import'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_loadError!, textAlign: TextAlign.center),
                ))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(context.tr(
                        'Paste multiple completed transaction SMS messages. Separate each message with a blank line. The app does not read your inbox.')),
                    const SizedBox(height: 6),
                    Text(context.tr(
                        'No transaction has been saved yet. Review transaction details before saving.')),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _messages,
                      minLines: 5,
                      maxLines: 10,
                      maxLength: 50000,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: context.tr('Bank SMS messages'),
                        hintText:
                            'Paste SMS 1\\n\\nPaste SMS 2\\n\\nPaste SMS 3',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _pasteFromClipboard,
                      icon: const Icon(Icons.content_paste),
                      label: Text(context.tr('Paste from clipboard')),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _saving ? null : _parseBatch,
                      icon: const Icon(Icons.playlist_add_check),
                      label: Text(context.tr('Detect and review batch')),
                    ),
                    if (_status != null) ...[
                      const SizedBox(height: 12),
                      Text(_status!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          )),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          )),
                    ],
                    if (_invalidMessages.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      ExpansionTile(
                        title: Text(
                            '${context.tr('Skipped SMS report')} (${_invalidMessages.length})'),
                        subtitle: Text(context.tr(
                            'These messages were not recognized and were not saved.')),
                        children: [
                          for (var i = 0; i < _invalidMessages.length; i++)
                            ListTile(
                              leading: const Icon(Icons.warning_amber_outlined),
                              title: Text(
                                  'SMS ${i + 1}: ${_rejectionLabel(_invalidMessages[i].reasonCode)}'),
                              subtitle: SelectableText(_invalidMessages[i].raw),
                            ),
                        ],
                      ),
                    ],
                    if (_items.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'Review ${_items.length} detected transactions',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                          'Selected: $selectedCount • Invalid SMS: $_invalidCount • Duplicates: $_duplicateCount'),
                      const SizedBox(height: 12),
                      for (var i = 0; i < _items.length; i++)
                        _buildReviewCard(_items[i], i),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed:
                            _saving || selectedCount == 0 ? null : _saveBatch,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.save_alt),
                        label: Text(_saving
                            ? 'Saving batch...'
                            : 'Save $selectedCount selected transactions'),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Selected valid rows are saved in one database transaction. If any selected row fails validation or has a duplicate bank reference, the entire batch rolls back.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Text(context.tr('Recent SMS import attempts'),
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    _buildImportHistory(),
                  ],
                ),
    );
  }
}
