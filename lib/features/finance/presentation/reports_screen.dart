import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import 'package:intl/intl.dart';

import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/preferences/date_format_preferences.dart';
import '../data/finance_repositories.dart';
import '../data/report_export_service.dart';

class ReportsScreen extends StatefulWidget {
  ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String _datePattern = DateFormatPreferences.defaultPattern;
  bool _loading = true;
  bool _exporting = false;
  int _trendMonths = 6;
  DateTime? _customRangeStart;
  DateTime? _customRangeEnd;
  bool _yearlyMode = false;
  String? _error;
  Map<String, Map<String, int>> _totalsByCurrency = {};
  Map<String, List<Map<String, Object?>>> _expensesByCurrency = {};
  Map<String, List<_TrendPoint>> _trendsByCurrency = {};
  List<_BudgetActual> _budgetActuals = [];
  List<Map<String, Object?>> _accountActivity = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) _load();
  }

  String _utc(DateTime value) => value.toUtc().toIso8601String();

  Future<void> _load() async {
    try {
      _datePattern = await DateFormatPreferences.load();
      final scope = ProfileAccessScope.of(context);
      final profileId = scope.databaseSession.activeProfileId;
      final db = scope.databaseSession.activeDatabaseHandle;
      if (profileId == null || db == null) {
        throw StateError('Select and unlock a profile to view reports.');
      }

      final start = _customRangeStart ??
          (_yearlyMode
              ? DateTime(_month.year, 1, 1)
              : DateTime(_month.year, _month.month));
      final end = _customRangeEnd != null
          ? DateTime(
              _customRangeEnd!.year,
              _customRangeEnd!.month,
              _customRangeEnd!.day + 1,
            )
          : _yearlyMode
              ? DateTime(_month.year + 1, 1, 1)
              : DateTime(_month.year, _month.month + 1);
      final fromUtc = _utc(start);
      final toUtc = _utc(end);

      final transactionRepository = TransactionRepository(profileId, db);
      final totals = await transactionRepository.cashFlowTotalsByCurrency(
        fromUtc: fromUtc,
        toUtc: toUtc,
      );
      final categoryRows =
          await transactionRepository.expenseCategoryTotalsByCurrency(
        fromUtc: fromUtc,
        toUtc: toUtc,
      );

      final accountActivity =
          await transactionRepository.accountActivityTotalsByCurrency(
        fromUtc: fromUtc,
        toUtc: toUtc,
      );

      // Build each calendar month's local boundaries independently, then
      // convert them to UTC. This avoids grouping transactions by UTC month
      // when the user's local month boundary differs from UTC.
      final trendEnd =
          _customRangeEnd ?? (_yearlyMode ? DateTime(_month.year, 12) : _month);
      final trendStart = DateTime(
        trendEnd.year,
        trendEnd.month - (_trendMonths - 1),
      );
      final trendRowsByMonth = <DateTime, Map<String, Map<String, int>>>{};
      final trendCurrencies = <String>{};
      for (var offset = 0; offset < _trendMonths; offset++) {
        final month = DateTime(trendStart.year, trendStart.month + offset);
        final monthEnd = DateTime(month.year, month.month + 1);
        final rows = await transactionRepository.cashFlowTotalsByCurrency(
          fromUtc: _utc(month),
          toUtc: _utc(monthEnd),
        );

        final monthValues = <String, Map<String, int>>{};
        for (final entry in rows.entries) {
          final currency = entry.key;
          trendCurrencies.add(currency);
          monthValues[currency] = {
            'income': entry.value['income_minor'] ?? 0,
            'expense': entry.value['expense_minor'] ?? 0,
          };
        }
        trendRowsByMonth[month] = monthValues;
      }

      final trendsMap = <String, List<_TrendPoint>>{};
      for (final currency in trendCurrencies) {
        trendsMap[currency] = [
          for (var offset = 0; offset < _trendMonths; offset++)
            () {
              final month =
                  DateTime(trendStart.year, trendStart.month + offset);
              final values = trendRowsByMonth[month]?[currency] ?? {};
              return _TrendPoint(
                month: month,
                incomeMinor: values['income'] ?? 0,
                expenseMinor: values['expense'] ?? 0,
              );
            }(),
        ];
      }

      final budgetRepository = BudgetRepository(profileId, db);
      final budgetRows = await budgetRepository.list();
      final budgetActuals = <_BudgetActual>[];
      for (final budget in budgetRows) {
        final spent = await budgetRepository.spentMinor(budget);
        budgetActuals.add(_BudgetActual(
          id: budget['id'] as String,
          name: budget['name'] as String,
          periodType: budget['period_type'] as String,
          periodStart:
              DateTime.parse(budget['period_start'] as String).toLocal(),
          periodEnd: DateTime.parse(budget['period_end'] as String).toLocal(),
          limitMinor: (budget['amount_minor'] as num).toInt(),
          spentMinor: spent,
          currencyCode: (budget['currency_code'] as String?) ?? 'INR',
          categoryId: budget['category_id'] as String?,
        ));
      }

      final totalsMap = <String, Map<String, int>>{
        for (final entry in totals.entries)
          entry.key: {
            'income_minor': entry.value['income_minor'] ?? 0,
            'expense_minor': entry.value['expense_minor'] ?? 0,
            'income_count': entry.value['income_count'] ?? 0,
            'expense_count': entry.value['expense_count'] ?? 0,
          },
      };

      final categoriesMap = <String, List<Map<String, Object?>>>{};
      for (final row in categoryRows) {
        final currency = row['currency_code'] as String;
        categoriesMap.putIfAbsent(currency, () => []).add(row);
      }

      if (!mounted) return;
      setState(() {
        _totalsByCurrency = totalsMap;
        _expensesByCurrency = categoriesMap;
        _trendsByCurrency = trendsMap;
        _budgetActuals = budgetActuals;
        _accountActivity = accountActivity;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _changeMonth(int offset) async {
    setState(() {
      _customRangeStart = null;
      _customRangeEnd = null;
      _month = _yearlyMode
          ? DateTime(_month.year + offset, _month.month)
          : DateTime(_month.year, _month.month + offset);
      _loading = true;
    });
    await _load();
  }

  Future<void> _selectCustomRange() async {
    final now = DateTime.now();
    final initialStart = _customRangeStart ??
        (_yearlyMode
            ? DateTime(_month.year, 1, 1)
            : DateTime(_month.year, _month.month, 1));
    final initialEnd = _customRangeEnd ??
        (_yearlyMode
            ? DateTime(_month.year, 12, 31)
            : DateTime(_month.year, _month.month + 1, 0));
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 10, 12, 31),
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
      helpText: context.tr('Select report date range'),
    );
    if (range == null || !mounted) return;
    setState(() {
      _customRangeStart =
          DateTime(range.start.year, range.start.month, range.start.day);
      _customRangeEnd =
          DateTime(range.end.year, range.end.month, range.end.day);
      _yearlyMode = false;
      _month = DateTime(range.end.year, range.end.month);
      _loading = true;
    });
    await _load();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    await _load();
  }

  String _csvTextCell(String value) {
    // Prevent spreadsheet formula execution from user-controlled text fields.
    final trimmed = value.trimLeft();
    final safe = trimmed.isNotEmpty && RegExp(r'^[=+\-@\t\r]').hasMatch(trimmed)
        ? "'$value"
        : value;
    return '"${safe.replaceAll('"', '""')}"';
  }

  String _decimalAmount(int minor) {
    final absolute = minor.abs();
    final sign = minor < 0 ? '-' : '';
    return '$sign${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
  }

  List<List<String>> _buildReportRows() {
    final rows = <List<String>>[
      [
        'record_type',
        'month',
        'currency_code',
        'metric',
        'category',
        'amount_minor',
        'amount',
        'transaction_count',
      ],
    ];

    final month = _customRangeStart != null
        ? '${DateFormat('yyyy-MM-dd').format(_customRangeStart!)}..${DateFormat('yyyy-MM-dd').format(_customRangeEnd!)}'
        : _yearlyMode
            ? _month.year.toString()
            : DateFormat('yyyy-MM').format(_month);
    for (final entry in _totalsByCurrency.entries) {
      final currency = entry.key;
      final totals = entry.value;
      final income = totals['income_minor'] ?? 0;
      final expense = totals['expense_minor'] ?? 0;
      final summary = <(String, int, int?)>[
        ('income', income, totals['income_count'] ?? 0),
        ('expense', expense, totals['expense_count'] ?? 0),
        ('net_cash_flow', income - expense, null),
      ];
      for (final item in summary) {
        rows.add([
          'summary',
          month,
          _csvTextCell(currency),
          item.$1,
          '',
          item.$2.toString(),
          _decimalAmount(item.$2),
          item.$3?.toString() ?? '',
        ]);
      }

      for (final category in _expensesByCurrency[currency] ?? []) {
        final amount = (category['expense_minor'] as num).toInt();
        rows.add([
          'expense_category',
          month,
          _csvTextCell(currency),
          'expense',
          _csvTextCell(category['category_name'] as String),
          amount.toString(),
          _decimalAmount(amount),
          (category['transaction_count'] as num).toInt().toString(),
        ]);
      }
    }

    // Preserve the exact month/currency values used by the on-screen trend.
    // Trend rows are explicit so spreadsheet users do not need to infer them
    // from the selected-month summary.
    for (final entry in _trendsByCurrency.entries) {
      for (final point in entry.value) {
        final pointMonth = DateFormat('yyyy-MM').format(point.month);
        for (final metric in <(String, int)>[
          ('income', point.incomeMinor),
          ('expense', point.expenseMinor),
        ]) {
          rows.add([
            'monthly_trend',
            pointMonth,
            _csvTextCell(entry.key),
            metric.$1,
            '',
            metric.$2.toString(),
            _decimalAmount(metric.$2),
            '',
          ]);
        }
      }
    }

    // Account activity is exported per account and currency for the same
    // selected date range. Transfers remain separate from income/expense.
    for (final activity in _accountActivity) {
      final currency = activity['currency_code'] as String;
      final accountName = activity['account_name'] as String;
      final values = <(String, int)>[
        ('income', (activity['income_minor'] as num).toInt()),
        ('expense', (activity['expense_minor'] as num).toInt()),
        ('transfer_in', (activity['transfer_in_minor'] as num).toInt()),
        ('transfer_out', (activity['transfer_out_minor'] as num).toInt()),
      ];
      for (final item in values) {
        rows.add([
          'account_activity',
          month,
          _csvTextCell(currency),
          item.$1,
          _csvTextCell(accountName),
          item.$2.toString(),
          _decimalAmount(item.$2),
          (activity['transaction_count'] as num).toInt().toString(),
        ]);
      }
    }

    // Budget records have no currency column in the schema; the current budget
    // workflow is explicitly INR-based, so the export labels them as INR.
    for (final budget in _budgetActuals) {
      final values = <(String, int)>[
        ('budget_limit', budget.limitMinor),
        ('budget_spent', budget.spentMinor),
        ('budget_remaining', budget.remainingMinor),
      ];
      for (final item in values) {
        rows.add([
          'budget_actual',
          DateFormat('yyyy-MM').format(budget.periodStart),
          budget.currencyCode,
          item.$1,
          _csvTextCell(budget.name),
          item.$2.toString(),
          _decimalAmount(item.$2),
          '',
        ]);
      }
    }

    return rows;
  }

  String _buildCsv() {
    return _buildReportRows().map((row) => row.join(',')).join('\r\n') + '\r\n';
  }

  Future<void> _exportPdf() async {
    if (_loading || _exporting || _error != null || _totalsByCurrency.isEmpty)
      return;
    setState(() => _exporting = true);
    try {
      final monthStamp = _customRangeStart != null
          ? '${DateFormat('yyyyMMdd').format(_customRangeStart!)}_${DateFormat('yyyyMMdd').format(_customRangeEnd!)}'
          : _yearlyMode
              ? 'year_${_month.year}'
              : DateFormat('yyyy_MM').format(_month);
      final pdfRows =
          _buildReportRows().map((row) => List<String>.from(row)).toList();
      for (var index = 1; index < pdfRows.length; index++) {
        final row = pdfRows[index];
        row[0] = context.tr(switch (row[0]) {
          'summary' => 'Summary',
          'expense_category' => 'Expense category',
          'monthly_trend' => 'Monthly trend',
          'budget_actual' => 'Budget actual',
          'account_activity' => 'Account activity',
          _ => row[0],
        });
        row[3] = context.tr(switch (row[3]) {
          'income' => 'Income',
          'expense' => 'Expense',
          'net_cash_flow' => 'Net cash flow',
          'budget_limit' => 'Budget limit',
          'budget_spent' => 'Budget spent',
          'budget_remaining' => 'Budget remaining',
          'transfer_in' => 'Transfer in',
          'transfer_out' => 'Transfer out',
          _ => row[3],
        });
      }
      final bytes = await ReportExportService.buildPdf(
        title: context.tr('Financial report'),
        subtitle: _customRangeStart != null
            ? '${DateFormat.yMMMd().format(_customRangeStart!)} - ${DateFormat.yMMMd().format(_customRangeEnd!)}'
            : _yearlyMode
                ? '${context.tr('Year')} ${_month.year}'
                : DateFormat.yMMMM().format(_month),
        headers: [
          context.tr('Record'),
          context.tr('Month'),
          context.tr('Currency'),
          context.tr('Metric'),
          context.tr('Category / Budget'),
          context.tr('Amount'),
        ],
        rows: pdfRows,
      );
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: context.tr('Export report as PDF'),
        fileName: 'my_money_manager_report_$monthStamp.pdf',
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(savedPath == null
            ? context.tr('Report export cancelled. No file was saved.')
            : context.tr('PDF report exported successfully.')),
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('${context.tr('Could not export report')}: $error')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportXlsx() async {
    if (_loading || _exporting || _error != null || _totalsByCurrency.isEmpty)
      return;
    setState(() => _exporting = true);
    try {
      final monthStamp = _customRangeStart != null
          ? '${DateFormat('yyyyMMdd').format(_customRangeStart!)}_${DateFormat('yyyyMMdd').format(_customRangeEnd!)}'
          : _yearlyMode
              ? 'year_${_month.year}'
              : DateFormat('yyyy_MM').format(_month);
      final bytes = ReportExportService.buildXlsx(rows: _buildReportRows());
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: context.tr('Export report as Excel'),
        fileName: 'my_money_manager_report_$monthStamp.xlsx',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(savedPath == null
            ? context.tr('Report export cancelled. No file was saved.')
            : context.tr('Excel report exported successfully.')),
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('${context.tr('Could not export report')}: $error')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportCsv() async {
    if (_loading || _exporting || _error != null || _totalsByCurrency.isEmpty) {
      return;
    }
    setState(() => _exporting = true);
    try {
      final monthStamp = _customRangeStart != null
          ? '${DateFormat('yyyyMMdd').format(_customRangeStart!)}_${DateFormat('yyyyMMdd').format(_customRangeEnd!)}'
          : _yearlyMode
              ? 'year_${_month.year}'
              : DateFormat('yyyy_MM').format(_month);
      final bytes = Uint8List.fromList([
        0xEF, 0xBB, 0xBF, // UTF-8 BOM for spreadsheet compatibility.
        ...utf8.encode(_buildCsv()),
      ]);
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: context.tr('Export financial report'),
        fileName: 'my_money_manager_report_$monthStamp.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedPath == null
                ? context.tr('Report export cancelled. No file was saved.')
                : context.tr('Report exported successfully.'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('${context.tr('Could not export report')}: $error')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _money(int minor, String currency) {
    final negative = minor < 0;
    final absolute = minor.abs();
    final symbol = currency == 'INR' ? '₹' : '$currency ';
    return '${negative ? '−' : ''}$symbol${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final monthLabel = _customRangeStart != null
        ? '${DateFormat.yMMMd().format(_customRangeStart!)} - ${DateFormat.yMMMd().format(_customRangeEnd!)}'
        : _yearlyMode
            ? '${context.tr('Year')} ${_month.year}'
            : DateFormat.yMMMM().format(_month);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Reports')),
        actions: [
          IconButton(
            tooltip: context.tr('Export report as PDF'),
            onPressed: _loading ||
                    _exporting ||
                    _error != null ||
                    _totalsByCurrency.isEmpty
                ? null
                : _exportPdf,
            icon: Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            tooltip: context.tr('Export report as Excel'),
            onPressed: _loading ||
                    _exporting ||
                    _error != null ||
                    _totalsByCurrency.isEmpty
                ? null
                : _exportXlsx,
            icon: Icon(Icons.table_view_outlined),
          ),
          IconButton(
            tooltip: context.tr('Export report as CSV'),
            onPressed: _loading ||
                    _exporting ||
                    _error != null ||
                    _totalsByCurrency.isEmpty
                ? null
                : _exportCsv,
            icon: _exporting
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: 'Refresh reports',
            onPressed: _loading || _exporting ? null : _refresh,
            icon: Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Card(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: context
                          .tr(_yearlyMode ? 'Previous year' : 'Previous month'),
                      onPressed: _loading ? null : () => _changeMonth(-1),
                      icon: Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        monthLabel,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('Toggle yearly report'),
                      onPressed: _loading
                          ? null
                          : () {
                              setState(() {
                                _yearlyMode = !_yearlyMode;
                                _customRangeStart = null;
                                _customRangeEnd = null;
                                _loading = true;
                              });
                              _load();
                            },
                      icon: Icon(
                        _yearlyMode
                            ? Icons.calendar_view_month
                            : Icons.calendar_today,
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('Choose custom date range'),
                      onPressed: _loading ? null : _selectCustomRange,
                      icon: Icon(Icons.date_range),
                    ),
                    IconButton(
                      tooltip:
                          context.tr(_yearlyMode ? 'Next year' : 'Next month'),
                      onPressed: _loading ? null : () => _changeMonth(1),
                      icon: Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 12),
            if (_loading)
              Padding(
                padding: EdgeInsets.all(36),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              )
            else if (_totalsByCurrency.isEmpty)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(context
                      .tr('No income or expense transactions in this month.')),
                ),
              )
            else ...[
              Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Income & expense trends'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 10),
                      SegmentedButton<int>(
                        segments: [
                          ButtonSegment(
                              value: 6, label: Text(context.tr('6 months'))),
                          ButtonSegment(
                              value: 12, label: Text(context.tr('12 months'))),
                        ],
                        selected: {_trendMonths},
                        onSelectionChanged: (selection) {
                          final selected = selection.first;
                          if (selected == _trendMonths) return;
                          setState(() {
                            _trendMonths = selected;
                            _loading = true;
                          });
                          _load();
                        },
                      ),
                      SizedBox(height: 14),
                      if (_trendsByCurrency.isEmpty)
                        Text(context
                            .tr('No income or expense history in this period.'))
                      else
                        for (final trend in _trendsByCurrency.entries) ...[
                          _TrendChartCard(
                            currency: trend.key,
                            points: trend.value,
                            money: _money,
                          ),
                          if (trend.key != _trendsByCurrency.keys.last)
                            Divider(height: 28),
                        ],
                      SizedBox(height: 4),
                      Text(
                        context.tr(
                            'Bars compare income and expenses month by month. Each currency is shown separately.'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 12),
              for (final entry in _totalsByCurrency.entries) ...[
                _CurrencyReportCard(
                  currency: entry.key,
                  totals: entry.value,
                  expenses: _expensesByCurrency[entry.key] ?? [],
                  money: _money,
                ),
                SizedBox(height: 12),
              ],
            ],
            if (_accountActivity.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                context.tr('Account activity'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              for (final activity in _accountActivity)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                activity['account_name'] as String,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(activity['currency_code'] as String),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 14,
                          runSpacing: 8,
                          children: [
                            _AccountActivityValue(
                              label: context.tr('Income'),
                              amount: (activity['income_minor'] as num).toInt(),
                              money: _money,
                              currency: activity['currency_code'] as String,
                            ),
                            _AccountActivityValue(
                              label: context.tr('Expense'),
                              amount:
                                  (activity['expense_minor'] as num).toInt(),
                              money: _money,
                              currency: activity['currency_code'] as String,
                            ),
                            _AccountActivityValue(
                              label: context.tr('Transfer in'),
                              amount: (activity['transfer_in_minor'] as num)
                                  .toInt(),
                              money: _money,
                              currency: activity['currency_code'] as String,
                            ),
                            _AccountActivityValue(
                              label: context.tr('Transfer out'),
                              amount: (activity['transfer_out_minor'] as num)
                                  .toInt(),
                              money: _money,
                              currency: activity['currency_code'] as String,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${context.tr('Transactions')}: ${activity['transaction_count']}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            if (_budgetActuals.isNotEmpty) ...[
              SizedBox(height: 16),
              Text(
                context.tr('Budget vs Actual'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 8),
              for (final budget in _budgetActuals)
                _BudgetActualCard(budget: budget, datePattern: _datePattern),
            ],
            SizedBox(height: 8),
            Text(
              context.tr('How this report is calculated'),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 6),
            Text(
              context.tr(
                  'Only non-deleted income and expense transactions dated within the selected month or custom date range are included. Transfers are excluded from income and expense totals. Different currencies are reported separately without conversion.'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetActual {
  _BudgetActual({
    required this.id,
    required this.name,
    required this.periodType,
    required this.periodStart,
    required this.periodEnd,
    required this.limitMinor,
    required this.spentMinor,
    required this.currencyCode,
    required this.categoryId,
  });

  final String id;
  final String name;
  final String periodType;
  final DateTime periodStart;
  final DateTime periodEnd;
  final int limitMinor;
  final int spentMinor;
  final String currencyCode;
  final String? categoryId;

  int get remainingMinor => limitMinor - spentMinor;
  bool get isOverBudget => spentMinor > limitMinor;
  double get progress =>
      limitMinor <= 0 ? 0 : (spentMinor / limitMinor).clamp(0.0, 1.0);
}

class _BudgetActualCard extends StatelessWidget {
  _BudgetActualCard({required this.budget, required this.datePattern});

  final _BudgetActual budget;
  final String datePattern;

  String _money(int minor) {
    final absolute = minor.abs();
    final symbol =
        budget.currencyCode == 'INR' ? '₹' : '${budget.currencyCode} ';
    return '${minor < 0 ? '−' : ''}$symbol${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final over = budget.isOverBudget;
    final approaching = !over &&
        budget.limitMinor > 0 &&
        budget.spentMinor >= budget.limitMinor - (budget.limitMinor ~/ 5);
    final statusLabel = over
        ? context.tr('Over budget')
        : approaching
            ? context.tr('Approaching budget (80%+)')
            : context.tr('Within budget');
    final period =
        '${DateFormat(datePattern).format(budget.periodStart)} – ${DateFormat(datePattern).format(budget.periodEnd.subtract(Duration(days: 1)))}';
    return Card(
      child: Padding(
        padding: EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    budget.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  budget.periodType.toUpperCase(),
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
            SizedBox(height: 4),
            Text(period, style: theme.textTheme.bodySmall),
            SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: Text('Actual: ${_money(budget.spentMinor)}')),
                Text('Budget: ${_money(budget.limitMinor)}'),
              ],
            ),
            SizedBox(height: 8),
            LinearProgressIndicator(
              value: budget.progress,
              minHeight: 8,
              color: over
                  ? theme.colorScheme.error
                  : approaching
                      ? theme.colorScheme.tertiary
                      : null,
            ),
            SizedBox(height: 7),
            Text(
              '$statusLabel • ${over ? 'Overspent by ${_money(budget.spentMinor - budget.limitMinor)}' : '${_money(budget.remainingMinor)} remaining'}',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: over
                    ? theme.colorScheme.error
                    : approaching
                        ? theme.colorScheme.tertiary
                        : theme.colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountActivityValue extends StatelessWidget {
  const _AccountActivityValue({
    required this.label,
    required this.amount,
    required this.money,
    required this.currency,
  });

  final String label;
  final int amount;
  final String Function(int, String) money;
  final String currency;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          Text(
            money(amount, currency),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      );
}

class _TrendPoint {
  _TrendPoint({
    required this.month,
    required this.incomeMinor,
    required this.expenseMinor,
  });

  final DateTime month;
  final int incomeMinor;
  final int expenseMinor;
}

class _TrendChartCard extends StatelessWidget {
  _TrendChartCard({
    required this.currency,
    required this.points,
    required this.money,
  });

  final String currency;
  final List<_TrendPoint> points;
  final String Function(int, String) money;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxValue = points.fold<int>(
      0,
      (current, point) => [
        current,
        point.incomeMinor,
        point.expenseMinor,
      ].reduce((a, b) => a > b ? a : b),
    );
    final scale = maxValue == 0 ? 1.0 : maxValue.toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(currency,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            )),
        SizedBox(height: 10),
        Row(
          children: [
            _TrendLegend(color: Color(0xFF238653), label: 'Income'),
            SizedBox(width: 16),
            _TrendLegend(color: theme.colorScheme.error, label: 'Expense'),
          ],
        ),
        SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final point in points)
                SizedBox(
                  width: 48,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      SizedBox(
                        height: 116,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _TrendBar(
                              value: point.incomeMinor,
                              scale: scale,
                              color: Color(0xFF238653),
                            ),
                            SizedBox(width: 3),
                            _TrendBar(
                              value: point.expenseMinor,
                              scale: scale,
                              color: theme.colorScheme.error,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 7),
                      Text(
                        DateFormat('MMM').format(point.month),
                        style: theme.textTheme.labelSmall,
                      ),
                      Text(
                        '${point.month.year}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: 10),
        Text(
          'Latest month: income ${money(points.last.incomeMinor, currency)}, expense ${money(points.last.expenseMinor, currency)}',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _TrendBar extends StatelessWidget {
  _TrendBar({
    required this.value,
    required this.scale,
    required this.color,
  });

  final int value;
  final double scale;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final height = value == 0 ? 2.0 : (value / scale * 104).clamp(4.0, 104.0);
    return Tooltip(
      message: value.toString(),
      child: Container(
        width: 12,
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
        ),
      ),
    );
  }
}

class _TrendLegend extends StatelessWidget {
  _TrendLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
}

class _CurrencyReportCard extends StatelessWidget {
  _CurrencyReportCard({
    required this.currency,
    required this.totals,
    required this.expenses,
    required this.money,
  });

  final String currency;
  final Map<String, int> totals;
  final List<Map<String, Object?>> expenses;
  final String Function(int, String) money;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final income = totals['income_minor'] ?? 0;
    final expense = totals['expense_minor'] ?? 0;
    final net = income - expense;
    final largestExpense = expenses.fold<int>(
      0,
      (largest, row) => (row['expense_minor'] as num).toInt() > largest
          ? (row['expense_minor'] as num).toInt()
          : largest,
    );

    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              currency,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 14),
            _ReportValue(
              label: 'Income',
              value: money(income, currency),
              color: Color(0xFF238653),
              count: totals['income_count'] ?? 0,
            ),
            SizedBox(height: 10),
            _ReportValue(
              label: 'Expenses',
              value: money(expense, currency),
              color: theme.colorScheme.error,
              count: totals['expense_count'] ?? 0,
            ),
            Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Net cash flow'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  money(net, currency),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color:
                        net < 0 ? theme.colorScheme.error : Color(0xFF238653),
                  ),
                ),
              ],
            ),
            if (expenses.isNotEmpty) ...[
              SizedBox(height: 18),
              Text(
                context.tr('Expense by category'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 10),
              for (final row in expenses)
                Builder(builder: (context) {
                  final amount = (row['expense_minor'] as num).toInt();
                  final ratio =
                      largestExpense == 0 ? 0.0 : amount / largestExpense;
                  return Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(row['category_name'] as String),
                            ),
                            Text(
                              money(amount, currency),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: ratio.clamp(0.0, 1.0),
                            minHeight: 7,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          '${row['transaction_count']} transactions',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ] else
              Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text(context
                    .tr('No expense transactions by category this month.')),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReportValue extends StatelessWidget {
  _ReportValue({
    required this.label,
    required this.value,
    required this.color,
    required this.count,
  });

  final String label;
  final String value;
  final Color color;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              Text(
                '$count transactions',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
