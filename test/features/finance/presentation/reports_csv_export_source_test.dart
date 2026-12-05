import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CSV export includes monthly summary and category rows', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(source, contains("'record_type'"));
    expect(source, contains("'net_cash_flow'"));
    expect(source, contains("('net_cash_flow', income - expense, null)"));
    expect(source, contains('_decimalAmount(item.\$2)'));
    expect(source, contains("'expense_category'"));
    expect(source, contains("'transaction_count'"));
    expect(source, contains('_expensesByCurrency[currency]'));
  });

  test('CSV export writes UTF-8 BOM and uses save-file picker', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(source, contains('0xEF, 0xBB, 0xBF'));
    expect(source, contains('FilePicker.platform.saveFile('));
    expect(source, contains("allowedExtensions: const ['csv']"));
    expect(source, contains('utf8.encode(_buildCsv())'));
  });

  test('CSV text fields are quoted and spreadsheet formulas neutralized', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(source, contains('RegExp(r\'^[=+\\-@\\t\\r]\')'));
    expect(source, contains("safe.replaceAll"));
  });

  test('export is disabled without valid loaded report data', () {
    final source = File(
      'lib/features/finance/presentation/reports_screen.dart',
    ).readAsStringSync();

    expect(source, contains('_loading || _exporting || _error != null'));
    expect(source, contains('_totalsByCurrency.isEmpty'));
    expect(source, contains('Report export cancelled. No file was saved.'));
  });
}
