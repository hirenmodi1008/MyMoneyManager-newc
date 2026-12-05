import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/features/finance/data/trackwallet_csv_importer.dart';

void main() {
  const importer = TrackWalletCsvImporter();

  CsvImportResult parseAmount(String amount) {
    // Commas inside a monetary amount must be quoted as one CSV field.
    final csvAmount = amount.contains(',') || amount.contains('"')
        ? '"' + amount.replaceAll('"', '""') + '"'
        : amount;
    return importer.parse(
      'Date,Amount,Type,Description\n'
      '2026-06-01,$csvAmount,Expense,Test\n',
    );
  }

  group('TrackWallet CSV amount parsing', () {
    test('accepts ungrouped, Western and Indian digit grouping', () {
      expect(parseAmount('1234567.89').rows.single.amountMinor, 123456789);
      expect(parseAmount('1,234,567.89').rows.single.amountMinor, 123456789);
      expect(parseAmount('12,34,567.89').rows.single.amountMinor, 123456789);
      expect(parseAmount('1,23,456').rows.single.amountMinor, 12345600);
      expect(parseAmount('₹ 12,34,567.89').rows.single.amountMinor, 123456789);
      expect(parseAmount('Rs. 1,234.50').rows.single.amountMinor, 123450);
      expect(parseAmount('INR -100').rows.single.amountMinor, 10000);
      expect(parseAmount('Rs. (1,000)').rows.single.amountMinor, 100000);
    });

    test('rejects malformed grouping rather than changing the amount', () {
      for (final amount in ['123,45', '12,3456', '1,,000', '1,234,56']) {
        expect(
          () => parseAmount(amount),
          throwsFormatException,
          reason: 'Should reject $amount',
        );
      }
    });

    test('rejects more than two decimal places and unsupported magnitude', () {
      expect(() => parseAmount('10.999'), throwsFormatException);
      expect(() => parseAmount('99999999999999999'), throwsFormatException);
    });

    test('preserves negative amount sign for expense inference', () {
      final row = parseAmount('-1,250.75').rows.single;
      expect(row.kind, 'expense');
      expect(row.amountMinor, 125075);
    });
  });

  test('supports CSV BOM, quoted commas and explicit multi-currency rows', () {
    final result = importer.parse(
      '\uFEFFDate,Amount,Type,Description,Account,Currency\n'
      '2026-06-01,"1,250.00",Expense,"Food, groceries",Cash,INR\n'
      '2026-06-02,25.50,Income,Salary,USD Wallet,USD\n',
    );
    expect(result.rows, hasLength(2));
    expect(result.rows.first.description, 'Food, groceries');
    expect(result.rows.first.currencyCode, 'INR');
    expect(result.rows.last.currencyCode, 'USD');
  });

  test('reports invalid calendar dates with source row numbers', () {
    final result = importer.parse(
      'Date,Amount,Type,Description,Currency\n'
      '31/02/2026,100,Expense,Bad date,INR\n'
      '2026-06-01,100,Expense,Valid row,INR\n',
    );
    expect(result.rows, hasLength(1));
    expect(result.errors, hasLength(1));
    expect(result.errors.single, contains('Row 2'));
  });

  test('rejects unclosed quotes and inconsistent column counts', () {
    expect(
      () => importer.parse('Date,Amount\n2026-06-01,"100'),
      throwsFormatException,
    );
    expect(
      () => importer.parse('Date,Amount\n2026-06-01,100,extra'),
      throwsFormatException,
    );
  });
}
