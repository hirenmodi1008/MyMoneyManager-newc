import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../data/finance_repositories.dart';
import '../data/trackwallet_csv_importer.dart';

class TrackWalletImportScreen extends StatefulWidget {
  TrackWalletImportScreen({super.key});

  @override
  State<TrackWalletImportScreen> createState() =>
      _TrackWalletImportScreenState();
}

class _TrackWalletImportScreenState extends State<TrackWalletImportScreen> {
  CsvImportResult? _result;
  List<Map<String, Object?>> _accounts = [];
  List<Map<String, Object?>> _categories = [];
  String? _accountId;
  final Map<String, String> _accountMappings = {};
  String? _fileName;
  bool _loading = false;
  bool _importing = false;
  String? _error;
  String? _status;

  String _id() =>
      'txn_import_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32).toRadixString(16)}';

  Future<void> _pickCsv() async {
    setState(() {
      _loading = true;
      _error = null;
      _status = null;
    });
    try {
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle: 'Select exported transactions CSV',
        type: FileType.custom,
        allowedExtensions: ['csv'],
        allowMultiple: false,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw StateError('The selected CSV file could not be read.');
      }
      final csv = utf8.decode(bytes, allowMalformed: false);
      final parsed = TrackWalletCsvImporter().parse(csv);

      final scope = ProfileAccessScope.of(context);
      final profileId = scope.databaseSession.activeProfileId;
      final database = scope.databaseSession.activeDatabaseHandle;
      if (profileId == null || database == null) {
        throw StateError('Unlock a profile before importing transactions.');
      }
      final accounts = await AccountRepository(profileId, database).list();
      final categories =
          await CategoryRepository(profileId, database).listAll();
      if (accounts.isEmpty)
        throw StateError('Create an account before importing transactions.');

      String? selectedAccount;
      final accountNames = {
        for (final account in accounts)
          (account['name'] as String).trim().toLowerCase():
              account['id'] as String,
      };
      final names = parsed.rows
          .map((row) => row.accountName?.trim().toLowerCase())
          .whereType<String>()
          .toSet();
      if (names.length == 1) selectedAccount = accountNames[names.first];
      selectedAccount ??= accounts.first['id'] as String;

      if (!mounted) return;
      setState(() {
        _result = parsed;
        _accounts = accounts;
        _categories = categories;
        _accountId = selectedAccount;
        _accountMappings
          ..clear()
          ..addEntries(accounts.map((account) => MapEntry(
                (account['name'] as String).trim().toLowerCase(),
                account['id'] as String,
              )));
        _fileName = file.name;
        _loading = false;
        _status =
            'Read ${parsed.rows.length} transaction rows. Review before importing.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not read CSV: $error';
        _status = null;
      });
    }
  }

  String _fingerprint({
    required String accountId,
    String? destinationAccountId,
    required String kind,
    required int amountMinor,
    required DateTime date,
    required String? note,
  }) {
    final localDate = date.toLocal();
    final day = '${localDate.year.toString().padLeft(4, '0')}-'
        '${localDate.month.toString().padLeft(2, '0')}-'
        '${localDate.day.toString().padLeft(2, '0')}';
    return '$accountId|${destinationAccountId ?? ''}|$kind|$amountMinor|$day|${(note ?? '').trim().toLowerCase()}';
  }

  Future<void> _import() async {
    final result = _result;
    final accountId = _accountId;
    if (result == null || accountId == null) return;
    final scope = ProfileAccessScope.of(context);
    final profileId = scope.databaseSession.activeProfileId;
    final database = scope.databaseSession.activeDatabaseHandle;
    if (profileId == null || database == null) {
      setState(() => _error = 'Profile is locked. Reopen it before importing.');
      return;
    }
    Map<String, Object?>? account;
    for (final item in _accounts) {
      if (item['id'] == accountId) {
        account = item;
        break;
      }
    }
    if (account == null) {
      setState(() => _error = 'Select a valid destination account.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('Import transactions?')),
        content: Text(
          'Import ${result.rows.length} reviewed rows using the account mappings shown below? '
          'Existing exact matches will be skipped. New rows are saved together: if one row fails validation or saving, none of the new rows are committed.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.tr('Import'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _importing = true;
      _error = null;
      _status = 'Checking existing transactions…';
    });
    var imported = 0;
    var skipped = 0;
    try {
      final repository = TransactionRepository(profileId, database);
      // Currency is validated against each row's resolved source account
      // below. The fallback account is only for rows without a CSV account
      // name; it must not constrain rows mapped to other active accounts.
      final known = <String>{};
      final pending = <MoneyTransactionRecord>[];
      for (final row in result.rows) {
        final sourceName =
            (row.sourceAccountName ?? row.accountName)?.trim().toLowerCase();
        final mappedSource = sourceName == null || sourceName.isEmpty
            ? accountId
            : _accountMappings[sourceName];
        final destinationName =
            row.destinationAccountName?.trim().toLowerCase();
        final mappedDestination =
            destinationName == null ? null : _accountMappings[destinationName];
        if (mappedSource == null ||
            (row.kind == 'transfer' && mappedDestination == null)) {
          throw StateError(
              'CSV row ${row.sourceRow} has an account name that is not mapped to an active app account.');
        }
        if (row.kind == 'transfer' && mappedSource == mappedDestination) {
          throw StateError(
              'CSV row ${row.sourceRow} maps both transfer sides to the same account.');
        }
        Map<String, Object?>? sourceAccount;
        Map<String, Object?>? destinationAccount;
        for (final item in _accounts) {
          if (item['id'] == mappedSource) sourceAccount = item;
          if (item['id'] == mappedDestination) destinationAccount = item;
        }
        if (sourceAccount == null ||
            sourceAccount['currency_code'] != row.currencyCode ||
            (row.kind == 'transfer' &&
                (destinationAccount == null ||
                    destinationAccount['currency_code'] != row.currencyCode))) {
          throw StateError(
              'CSV row ${row.sourceRow} account mapping has a missing account or currency mismatch. No transactions were imported.');
        }
        final occurredAtLocal =
            DateTime(row.date.year, row.date.month, row.date.day);
        final dayStartUtc = occurredAtLocal.toUtc().toIso8601String();
        final nextDayStartUtc = DateTime(
          row.date.year,
          row.date.month,
          row.date.day + 1,
        ).toUtc().toIso8601String();
        final note = row.description.isEmpty ? null : row.description;
        final fingerprint = _fingerprint(
          accountId: mappedSource,
          destinationAccountId: mappedDestination,
          kind: row.kind,
          amountMinor: row.amountMinor,
          date: row.date,
          note: note,
        );

        if (known.contains(fingerprint)) {
          skipped++;
          continue;
        }

        // Search SQLite by indexed financial fields and the complete local-day
        // UTC interval. This checks the full transaction history, not only a
        // truncated in-memory page such as the former 5,000-row query.
        final possibleMatches = await database.rawQuery("""
          SELECT note
          FROM money_transactions
          WHERE is_deleted = 0
            AND account_id = ?
            AND destination_account_id IS ?
            AND kind = ?
            AND amount_minor = ?
            AND occurred_at >= ?
            AND occurred_at < ?
        """, [
          mappedSource,
          mappedDestination,
          row.kind,
          row.amountMinor,
          dayStartUtc,
          nextDayStartUtc,
        ]);
        final normalizedNote = (note ?? '').trim().toLowerCase();
        final duplicate = possibleMatches.any(
          (match) =>
              (match['note'] as String? ?? '').trim().toLowerCase() ==
              normalizedNote,
        );
        if (duplicate) {
          known.add(fingerprint);
          skipped++;
          continue;
        }

        String? categoryId;
        final categoryName = row.categoryName?.trim().toLowerCase();
        if (row.kind != 'transfer' &&
            categoryName != null &&
            categoryName.isNotEmpty) {
          for (final category in _categories) {
            if ((category['name'] as String).trim().toLowerCase() ==
                    categoryName &&
                category['kind'] == row.kind) {
              categoryId = category['id'] as String;
              break;
            }
          }
        }

        pending.add(MoneyTransactionRecord(
          id: _id(),
          kind: row.kind,
          amountMinor: row.amountMinor,
          occurredAt: occurredAtLocal.toUtc().toIso8601String(),
          accountId: mappedSource,
          destinationAccountId: mappedDestination,
          currencyCode: row.currencyCode,
          categoryId: categoryId,
          note: note,
        ));
        known.add(fingerprint);
      }

      // All new rows and their audit events commit together. A single invalid
      // row or storage failure rolls the complete pending batch back.
      await repository.createMany(pending);
      try {
        await scope.notificationRuntime.refreshActiveProfile();
      } catch (_) {
        // Imported transactions remain committed if notifications are unavailable.
      }
      imported = pending.length;
      if (!mounted) return;
      setState(() {
        _importing = false;
        _status =
            'Import complete: $imported added, $skipped duplicates skipped. New transactions were committed as one batch.';
        _result = null;
        _fileName = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = 'Import stopped: $error';
        _status = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final accountId = _accountId;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Import TrackWallet data'))),
      body: ListView(
        padding: EdgeInsets.all(20),
        children: [
          Icon(Icons.file_upload_outlined, size: 48),
          SizedBox(height: 12),
          Text(context.tr('Import transactions from CSV'),
              style: Theme.of(context).textTheme.titleLarge),
          SizedBox(height: 8),
          Text(
            context.tr(
                'Choose a CSV transaction export. The importer recognizes common Date, Amount, Type, Description, Account, From Account, To Account, Category and Currency columns. Transfers require explicit source and destination account columns. Review the preview and choose the destination account before importing.'),
          ),
          SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _loading || _importing ? null : _pickCsv,
            icon: Icon(Icons.folder_open),
            label: Text(context.tr('Choose CSV file')),
          ),
          if (_fileName != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.description_outlined),
              title: Text(_fileName!),
              subtitle: Text('${result?.rows.length ?? 0} recognized rows'),
            ),
          if (_loading || _importing) ...[
            SizedBox(height: 12),
            LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            SizedBox(height: 12),
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          if (_status != null) ...[
            SizedBox(height: 12),
            Text(_status!),
          ],
          if (result != null) ...[
            SizedBox(height: 20),
            Text(context.tr('Destination account'),
                style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: accountId,
              decoration: InputDecoration(border: OutlineInputBorder()),
              items: _accounts
                  .map((account) => DropdownMenuItem(
                        value: account['id'] as String,
                        child: Text(
                            '${account['name']} (${account['currency_code']})'),
                      ))
                  .toList(),
              onChanged: _importing
                  ? null
                  : (value) => setState(() => _accountId = value),
            ),
            SizedBox(height: 16),
            if (result.rows.any((row) =>
                row.accountName != null ||
                row.sourceAccountName != null ||
                row.destinationAccountName != null)) ...[
              Text('CSV account mapping',
                  style: Theme.of(context).textTheme.titleMedium),
              SizedBox(height: 8),
              for (final csvName in result.rows
                  .expand((row) => [
                        row.sourceAccountName ?? row.accountName,
                        row.destinationAccountName
                      ])
                  .whereType<String>()
                  .map((name) => name.trim())
                  .where((name) => name.isNotEmpty)
                  .toSet())
                Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: DropdownButtonFormField<String>(
                    value: _accountMappings[csvName.toLowerCase()],
                    decoration: InputDecoration(
                        labelText: csvName, border: OutlineInputBorder()),
                    items: _accounts
                        .map((account) => DropdownMenuItem<String>(
                              value: account['id'] as String,
                              child: Text(
                                  '${account['name']} (${account['currency_code']})'),
                            ))
                        .toList(),
                    onChanged: _importing
                        ? null
                        : (value) => setState(() {
                              if (value == null) {
                                _accountMappings.remove(csvName.toLowerCase());
                              } else {
                                _accountMappings[csvName.toLowerCase()] = value;
                              }
                            }),
                  ),
                ),
            ],
            SizedBox(height: 16),
            Text('Preview: first ${result.rows.length.clamp(0, 20)} rows',
                style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: 8),
            for (final row in result.rows.take(20))
              Card(
                child: ListTile(
                  title: Text(
                      row.description.isEmpty
                          ? row.kind.toUpperCase()
                          : row.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                      '${row.date.day.toString().padLeft(2, '0')}/${row.date.month.toString().padLeft(2, '0')}/${row.date.year} • ${row.kind.toUpperCase()} • ${row.currencyCode}${row.categoryName == null ? '' : ' • ${row.categoryName}'}'),
                  trailing: Text((row.amountMinor / 100).toStringAsFixed(2)),
                ),
              ),
            if (result.rows.length > 20)
              Text('And ${result.rows.length - 20} more rows…'),
            if (result.errors.isNotEmpty) ...[
              SizedBox(height: 8),
              Text(
                  '${result.errors.length} rows could not be parsed and will be skipped.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
              for (final error in result.errors.take(5))
                Text(error, style: Theme.of(context).textTheme.bodySmall),
            ],
            SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _importing || accountId == null ? null : _import,
              icon: Icon(Icons.file_download_done),
              label: Text('Import ${result.rows.length} transactions'),
            ),
          ],
          SizedBox(height: 8),
          Text(
              context.tr(
                  'Import is atomic: if a new row fails validation or saving, none of the new rows are committed. Existing duplicates are skipped.'),
              style: TextStyle(fontSize: 12)),
          SizedBox(height: 16),
          Text(
            context.tr(
                'Important: the public TrackWallet store listing currently describes PDF export. This importer accepts CSV files with recognizable transaction columns. If your TrackWallet version exports only PDF, this CSV importer cannot read that PDF file.'),
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }
}
