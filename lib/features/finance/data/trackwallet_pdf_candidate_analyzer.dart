/// Conservative review-only scanner for text extracted from PDF reports.
///
/// It validates calendar dates, excludes date digits from amount matching,
/// and parses monetary tokens without deciding transaction direction/currency.
class TrackWalletPdfCandidateAnalyzer {
  const TrackWalletPdfCandidateAnalyzer();

  static final RegExp _datePattern = RegExp(
    r'(?<!\d)(?:\d{1,2}[/-]\d{1,2}[/-]\d{2,4}|\d{4}-\d{1,2}-\d{1,2})(?!\d)',
  );
  static final RegExp _amountPattern = RegExp(
    r'(?<![\w./-])(?:₹|INR\s*|Rs\.?\s*)?\s*-?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d{1,2})?(?![\w./-])',
    caseSensitive: false,
  );

  TrackWalletPdfCandidateReport analyze(String text) {
    final lines = text.split(RegExp(r'\r?\n'));
    final candidates = <TrackWalletPdfCandidateLine>[];
    final unmatched = <TrackWalletPdfUnmatchedLine>[];

    for (var index = 0; index < lines.length; index++) {
      final line = lines[index].trim();
      if (line.isEmpty) continue;

      final dateMatch = _datePattern.firstMatch(line);
      final parsedDate =
          dateMatch == null ? null : _parseDate(dateMatch.group(0)!);
      final maskedLine = dateMatch == null
          ? line
          : line.replaceRange(
              dateMatch.start,
              dateMatch.end,
              ' ' * (dateMatch.end - dateMatch.start),
            );
      final amountMatches = _amountPattern
          .allMatches(maskedLine)
          .map((match) => _parseAmount(match.group(0)!))
          .whereType<TrackWalletPdfAmount>()
          .toList();

      if (dateMatch != null && parsedDate != null && amountMatches.isNotEmpty) {
        candidates.add(TrackWalletPdfCandidateLine(
          lineNumber: index + 1,
          text: line,
          dateText: dateMatch.group(0)!,
          normalizedDate: parsedDate,
          amounts: amountMatches,
          needsReview: true,
        ));
      } else {
        final reason = dateMatch == null
            ? 'No supported numeric date found'
            : parsedDate == null
                ? 'Date is not a valid calendar date'
                : 'No valid monetary amount found after excluding date digits';
        unmatched.add(TrackWalletPdfUnmatchedLine(
          lineNumber: index + 1,
          text: line,
          reason: reason,
        ));
      }
    }

    return TrackWalletPdfCandidateReport(
      totalNonEmptyLines: candidates.length + unmatched.length,
      candidates: candidates,
      unmatched: unmatched,
    );
  }

  DateTime? _parseDate(String value) {
    final parts = value.split(RegExp(r'[/-]'));
    int year;
    int month;
    int day;
    if (RegExp(r'^\d{4}-').hasMatch(value)) {
      year = int.parse(parts[0]);
      month = int.parse(parts[1]);
      day = int.parse(parts[2]);
    } else {
      day = int.parse(parts[0]);
      month = int.parse(parts[1]);
      year = int.parse(parts[2]);
      if (parts[2].length == 2) year += 2000;
    }
    if (year < 1900 || year > 2200 || month < 1 || month > 12 || day < 1) {
      return null;
    }
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  TrackWalletPdfAmount? _parseAmount(String raw) {
    var normalized = raw
        .replaceAll(RegExp(r'₹|INR|Rs\.?', caseSensitive: false), '')
        .replaceAll(',', '')
        .replaceAll(RegExp(r'\s+'), '')
        .trim();
    if (normalized.isEmpty || normalized == '-') return null;
    final value = double.tryParse(normalized);
    if (value == null || !value.isFinite || value == 0) return null;
    return TrackWalletPdfAmount(raw: raw.trim(), normalizedValue: value);
  }
}

class TrackWalletPdfAmount {
  const TrackWalletPdfAmount({
    required this.raw,
    required this.normalizedValue,
  });
  final String raw;
  final double normalizedValue;
}

class TrackWalletPdfCandidateLine {
  const TrackWalletPdfCandidateLine({
    required this.lineNumber,
    required this.text,
    required this.dateText,
    required this.normalizedDate,
    required this.amounts,
    required this.needsReview,
  });
  final int lineNumber;
  final String text;
  final String dateText;
  final DateTime normalizedDate;
  final List<TrackWalletPdfAmount> amounts;
  final bool needsReview;
}

class TrackWalletPdfUnmatchedLine {
  const TrackWalletPdfUnmatchedLine({
    required this.lineNumber,
    required this.text,
    required this.reason,
  });
  final int lineNumber;
  final String text;
  final String reason;
}

class TrackWalletPdfCandidateReport {
  const TrackWalletPdfCandidateReport({
    required this.totalNonEmptyLines,
    required this.candidates,
    required this.unmatched,
  });
  final int totalNonEmptyLines;
  final List<TrackWalletPdfCandidateLine> candidates;
  final List<TrackWalletPdfUnmatchedLine> unmatched;
}
