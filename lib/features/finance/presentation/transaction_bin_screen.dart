import 'package:flutter/material.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/preferences/date_format_preferences.dart';
import '../data/finance_repositories.dart';

class TransactionBinScreen extends StatefulWidget {
  const TransactionBinScreen({super.key});
  @override
  State<TransactionBinScreen> createState() => _TransactionBinScreenState();
}

class _TransactionBinScreenState extends State<TransactionBinScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, Object?>> _rows = [];
  Map<String, String> _accounts = {};
  Map<String, String> _categories = {};
  String _search = '';
  String _datePattern = DateFormatPreferences.defaultPattern;
  int _loadGeneration = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _load(showLoading: true);
  }

  Future<void> _load({String? search, bool showLoading = false}) async {
    final generation = ++_loadGeneration;
    final requestedSearch = search ?? _search;
    if (showLoading && mounted) setState(() => _loading = true);
    try {
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (pid == null || db == null)
        throw StateError('Unlock a profile to open Bin.');
      final accounts =
          await AccountRepository(pid, db).list(includeArchived: true);
      final categories = await db.query('categories', where: 'is_archived = 0');
      final rows = await TransactionRepository(pid, db)
          .listDeleted(query: requestedSearch);
      final datePattern = await DateFormatPreferences.load();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _accounts = {
          for (final a in accounts) a['id'] as String: a['name'] as String
        };
        _categories = {
          for (final c in categories) c['id'] as String: c['name'] as String
        };
        _datePattern = datePattern;
        _rows = rows;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  String _money(Object? value) {
    final n = (value as num?)?.toInt() ?? 0;
    return '₹${n ~/ 100}.${(n % 100).abs().toString().padLeft(2, '0')}';
  }

  Future<void> _restore(Map<String, Object?> row) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Restore transaction?'),
              content: const Text(
                  'This transaction will return to active history and affect its account balance again.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Restore')),
              ],
            ));
    if (yes != true || !mounted) return;
    try {
      final scope = ProfileAccessScope.of(context);
      final pid = scope.databaseSession.activeProfileId!;
      final db = scope.databaseSession.activeDatabaseHandle!;
      await TransactionRepository(pid, db).restore(row['id'] as String);
      await _load(showLoading: true);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Transaction restored.')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Restore failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Bin / Trash'), actions: [
          IconButton(
              onPressed: () => _load(showLoading: true),
              icon: const Icon(Icons.refresh)),
        ]),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, textAlign: TextAlign.center),
                  ))
                : Column(children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: TextField(
                        onChanged: (value) {
                          _search = value;
                          _load(search: value);
                        },
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          labelText: 'Search deleted transactions',
                          suffixIcon: _search.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _search = '';
                                    setState(() {});
                                    _load(search: '');
                                  },
                                  icon: const Icon(Icons.clear),
                                ),
                        ),
                      ),
                    ),
                    if (_rows.isEmpty)
                      Expanded(
                          child: Center(
                              child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.delete_outline, size: 48),
                          const SizedBox(height: 10),
                          Text(_search.trim().isEmpty
                              ? 'Bin is empty'
                              : 'No matching deleted transactions'),
                          const SizedBox(height: 4),
                          Text(
                              _search.trim().isEmpty
                                  ? 'Deleted transactions will appear here.'
                                  : 'Try another search or clear the search field.',
                              style: const TextStyle(color: Colors.grey)),
                        ],
                      )))
                    else ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: Row(children: [
                          const Icon(Icons.info_outline, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(
                            'Restore a transaction to include it in balances and reports again.',
                            style: Theme.of(context).textTheme.bodySmall,
                          )),
                        ]),
                      ),
                      Expanded(
                          child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                        itemCount: _rows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, i) {
                          final r = _rows[i];
                          final kind = r['kind'] as String;
                          final date = DateTime.tryParse(
                                  r['occurred_at'] as String? ?? '')
                              ?.toLocal();
                          final deletedAt = DateTime.tryParse(
                                  r['deleted_at'] as String? ?? '')
                              ?.toLocal();
                          final account =
                              _accounts[r['account_id']] ?? 'Unknown account';
                          final dest = _accounts[r['destination_account_id']];
                          final cat = _categories[r['category_id']];
                          final note = (r['note'] as String?)?.trim();
                          return Card(
                              child: ListTile(
                            leading: const CircleAvatar(
                                child: Icon(Icons.delete_outline)),
                            title: Text(
                                note?.isNotEmpty == true
                                    ? note!
                                    : kind.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                [
                                  if (date != null)
                                    'Transaction: ${DateFormatPreferences.format(date, _datePattern)}',
                                  if (deletedAt != null)
                                    'Deleted: ${DateFormatPreferences.format(deletedAt, _datePattern)}',
                                  if (cat != null) cat,
                                  kind == 'transfer'
                                      ? '$account → ${dest ?? 'Unknown account'}'
                                      : account,
                                ].join(' • '),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(_money(r['amount_minor']),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                TextButton(
                                    onPressed: () => _restore(r),
                                    child: const Text('Restore')),
                              ],
                            ),
                          ));
                        },
                      )),
                    ],
                  ]),
      );
}
