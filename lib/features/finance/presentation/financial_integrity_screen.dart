import 'package:flutter/material.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../data/finance_repositories.dart';

class FinancialIntegrityScreen extends StatefulWidget {
  const FinancialIntegrityScreen({super.key});

  @override
  State<FinancialIntegrityScreen> createState() =>
      _FinancialIntegrityScreenState();
}

class _FinancialIntegrityScreenState extends State<FinancialIntegrityScreen> {
  bool _loading = true;
  String? _error;
  List<FinancialIntegrityFinding> _findings = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading && _error == null && _findings.isEmpty) {
      _runAudit();
    }
  }

  Future<void> _runAudit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final scope = ProfileAccessScope.of(context);
      final profileId = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (profileId == null || db == null) {
        throw StateError(
            'Select and unlock a profile to audit financial data.');
      }
      final findings =
          await FinancialIntegrityAuditRepository(profileId, db).run();
      if (!mounted) return;
      setState(() {
        _findings = findings;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Financial data integrity'),
        actions: [
          IconButton(
            tooltip: 'Run audit again',
            onPressed: _loading ? null : _runAudit,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            Icon(
                              _findings.isEmpty
                                  ? Icons.verified_outlined
                                  : Icons.warning_amber_rounded,
                              size: 32,
                              color: _findings.isEmpty
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.error,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _findings.isEmpty
                                        ? 'No inconsistencies found'
                                        : '${_findings.length} issue(s) found',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Read-only checks. No financial records were changed.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_findings.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(18),
                          child: Text(
                            'Checked ledger settlement totals, linked settlement transactions, transaction references and budget configuration.',
                          ),
                        ),
                      )
                    else
                      for (final finding in _findings)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.error_outline),
                            title: Text(finding.message),
                            subtitle: Text(
                              '${finding.entityType} · ${finding.entityId}\n${finding.code}',
                            ),
                            isThreeLine: true,
                          ),
                        ),
                  ],
                ),
    );
  }
}
