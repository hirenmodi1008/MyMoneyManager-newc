/// Flexible CSV transaction importer for TrackWallet-style exported data.
///
/// This parser does not assume an undocumented TrackWallet CSV schema. It
/// recognizes common transaction column names and returns rows for review.
class ImportedFinanceRow {
  const ImportedFinanceRow({
    required this.sourceRow,
    required this.date,
    required this.kind,
    required this.amountMinor,
    required this.description,
    this.accountName,
    this.sourceAccountName,
    this.destinationAccountName,
    this.categoryName,
    this.currencyCode = 'INR',
  });

  final int sourceRow;
  final DateTime date;
  final String kind;
  final int amountMinor;
  final String description;
  final String? accountName;
  final String? sourceAccountName;
  final String? destinationAccountName;
  final String? categoryName;
  final String currencyCode;
}

class CsvImportResult {
  const CsvImportResult({
    required this.rows,
    required this.errors,
    required this.headers,
  });

  final List<ImportedFinanceRow> rows;
  final List<String> errors;
  final List<String> headers;
}

class TrackWalletCsvImporter {
  const TrackWalletCsvImporter();

  static const int maxRows = 5000;

  CsvImportResult parse(String input) {
    if (input.length > 10 * 1024 * 1024) {
      throw ArgumentError('CSV file is larger than the 10 MB import limit.');
    }
    final clean = input.replaceFirst('\uFEFF', '').trim();
    if (clean.isEmpty) throw const FormatException('CSV file is empty.');
    final table = _decodeCsv(clean);
    if (table.length < 2) {
      throw const FormatException(
          'CSV must contain a header and at least one data row.');
    }
    if (table.length - 1 > maxRows) {
      throw ArgumentError(
          'CSV contains more than $maxRows transaction rows. Split the file into smaller imports.');
    }
    final headers = table.first.map(_normalize).toList(growable: false);
    final dateIndex = _find(headers,
        const ['date', 'transaction date', 'occurred at', 'datetime', 'time']);
    final amountIndex =
        _find(headers, const ['amount', 'transaction amount', 'value', 'sum']);
    final typeIndex = _find(headers, const [
      'type',
      'transaction type',
      'kind',
      'income/expense',
      'transaction'
    ]);
    final descriptionIndex = _find(headers, const [
      'description',
      'note',
      'notes',
      'merchant',
      'payee',
      'title',
      'name'
    ]);
    final accountIndex = _find(headers,
        const ['account', 'account name', 'wallet', 'payment account']);
    final sourceAccountIndex = _find(headers, const [
      'from account',
      'source account',
      'transfer from',
      'from wallet'
    ]);
    final destinationAccountIndex = _find(headers, const [
      'to account',
      'destination account',
      'transfer to',
      'to wallet'
    ]);
    final categoryIndex = _find(headers, const ['category', 'category name']);
    final currencyIndex = _find(headers, const ['currency', 'currency code']);

    if (dateIndex == null || amountIndex == null) {
      throw const FormatException(
          'CSV needs recognizable Date and Amount columns.');
    }

    final rows = <ImportedFinanceRow>[];
    final errors = <String>[];
    for (var index = 1; index < table.length; index++) {
      final fields = table[index];
      if (fields.every((field) => field.trim().isEmpty)) continue;
      final rowNumber = index + 1;
      try {
        String field(int? column) => column == null || column >= fields.length
            ? ''
            : fields[column].trim();
        final date = _parseDate(field(dateIndex));
        final amount = _parseAmount(field(amountIndex));
        if (amount == 0)
          throw const FormatException('Amount is zero or invalid.');
        final explicitType = field(typeIndex).toLowerCase();
        final negative = amount < 0;
        final kind = _kind(explicitType, negative);
        final accountName = _nullable(field(accountIndex));
        final sourceAccountName = _nullable(field(sourceAccountIndex)) ??
            (kind == 'transfer' ? accountName : null);
        final destinationAccountName =
            _nullable(field(destinationAccountIndex));
        if (kind == 'transfer' &&
            (sourceAccountName == null || destinationAccountName == null)) {
          throw const FormatException(
              'Transfer rows require explicit From Account and To Account columns.');
        }
        if (kind == 'transfer' &&
            sourceAccountName!.toLowerCase() ==
                destinationAccountName!.toLowerCase()) {
          throw const FormatException(
              'Transfer source and destination accounts must be different.');
        }
        final currency = field(currencyIndex).toUpperCase();
        final description = field(descriptionIndex);
        rows.add(ImportedFinanceRow(
          sourceRow: rowNumber,
          date: date,
          kind: kind,
          amountMinor: amount.abs(),
          description: description,
          accountName: accountName,
          sourceAccountName: sourceAccountName,
          destinationAccountName: destinationAccountName,
          categoryName: _nullable(field(categoryIndex)),
          currencyCode: currency.isEmpty ? 'INR' : currency,
        ));
      } on FormatException catch (error) {
        errors.add('Row $rowNumber: ${error.message}');
      } on ArgumentError catch (error) {
        errors.add('Row $rowNumber: ${error.message}');
      }
    }
    if (rows.isEmpty) {
      throw FormatException(
        errors.isEmpty
            ? 'No transaction rows found.'
            : errors.take(3).join('\n'),
      );
    }
    return CsvImportResult(
      rows: List.unmodifiable(rows),
      errors: List.unmodifiable(errors),
      headers: List.unmodifiable(table.first),
    );
  }

  List<List<String>> _decodeCsv(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var quoted = false;
    for (var i = 0; i < input.length; i++) {
      final char = input[i];
      if (quoted) {
        if (char == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          field.write(char);
        }
      } else if (char == '"' && field.isEmpty) {
        quoted = true;
      } else if (char == ',') {
        row.add(field.toString());
        field.clear();
      } else if (char == '\n' || char == '\r') {
        if (char == '\r' && i + 1 < input.length && input[i + 1] == '\n') i++;
        row.add(field.toString());
        field.clear();
        if (row.any((value) => value.trim().isNotEmpty)) rows.add(row);
        row = <String>[];
      } else {
        field.write(char);
      }
    }
    if (quoted)
      throw const FormatException('CSV contains an unclosed quoted field.');
    row.add(field.toString());
    if (row.any((value) => value.trim().isNotEmpty)) rows.add(row);
    final width = rows.first.length;
    for (var i = 1; i < rows.length; i++) {
      if (rows[i].length != width) {
        throw FormatException(
            'CSV row ${i + 1} has a different number of columns.');
      }
    }
    return rows;
  }

  String _normalize(String value) => value
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[_-]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ');

  int? _find(List<String> headers, List<String> names) {
    for (var i = 0; i < headers.length; i++) {
      if (names.contains(headers[i])) return i;
    }
    return null;
  }

  DateTime _parseDate(String value) {
    final clean = value.trim();
    final iso = DateTime.tryParse(clean);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);
    final match =
        RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})$').firstMatch(clean);
    if (match == null) throw const FormatException('Date is not recognized.');
    final first = int.parse(match.group(1)!);
    final second = int.parse(match.group(2)!);
    final year = int.parse(match.group(3)!);
    // Ambiguous numeric dates are interpreted as DD/MM/YYYY, common in India.
    final date = DateTime(year, second, first);
    if (date.year != year || date.month != second || date.day != first) {
      throw const FormatException('Date is not a valid calendar date.');
    }
    return date;
  }

  int _parseAmount(String value) {
    var clean = value.trim().replaceAll('₹', '').trim();
    clean = clean
        .replaceFirst(
          RegExp(r'^(?:INR|Rs\\.?)\\s*', caseSensitive: false),
          '',
        )
        .trim();
    var negative = false;
    if (clean.startsWith('(') && clean.endsWith(')')) {
      negative = true;
      clean = clean.substring(1, clean.length - 1);
    }
    if (clean.startsWith('-')) {
      negative = true;
      clean = clean.substring(1);
    } else if (clean.startsWith('+')) {
      clean = clean.substring(1);
    }
    clean = clean
        .replaceFirst(RegExp(r'^(?:INR|Rs\.?)\s*', caseSensitive: false), '')
        .trim();
    // Accept ungrouped, Western (1,234,567) and Indian (12,34,567)
    // digit grouping. Reject malformed grouping instead of silently deleting
    // commas and changing the imported financial amount.
    const groupedInteger =
        r'(?:\d+|\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})+,\d{3})';
    if (!RegExp('^$groupedInteger(?:\\.\\d{1,2})?\$').hasMatch(clean)) {
      throw const FormatException(
        'Amount is not a valid number with up to 2 decimals and valid digit grouping.',
      );
    }
    clean = clean.replaceAll(',', '');
    final parts = clean.split('.');
    final whole = int.tryParse(parts.first);
    if (whole == null || whole > (1 << 52)) {
      throw const FormatException('Amount is outside the supported range.');
    }
    final minor = whole * 100 +
        (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
    return negative ? -minor : minor;
  }

  String _kind(String explicit, bool negative) {
    if (RegExp(r'\b(transfer|transferred|account transfer)\b')
        .hasMatch(explicit)) return 'transfer';
    if (RegExp(r'\b(income|credit|credited|deposit|received)\b')
        .hasMatch(explicit)) return 'income';
    if (RegExp(r'\b(expense|debit|debited|withdrawal|spent|payment)\b')
        .hasMatch(explicit)) return 'expense';
    if (explicit.isNotEmpty && explicit != 'transaction') {
      throw const FormatException('Transaction type is not recognized.');
    }
    return negative ? 'expense' : 'income';
  }

  String? _nullable(String value) => value.isEmpty ? null : value;
}
