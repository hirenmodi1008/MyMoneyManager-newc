/// Conservative parser for user-provided bank SMS text.
///
/// It never reads the device inbox, requests SMS permissions, or saves a
/// transaction. Callers must show the parsed result for review.
class BankSmsCandidate {
  const BankSmsCandidate({
    required this.amountMinor,
    required this.kind,
    required this.rawMessage,
    this.sender,
    this.reference,
    this.merchant,
    this.accountSuffix,
    this.suggestedLocalDateTime,
  });

  final int amountMinor;
  final String kind;
  final String rawMessage;
  final String? sender;
  final String? reference;
  final String? merchant;
  final String? accountSuffix;
  final DateTime? suggestedLocalDateTime;
}

class BankSmsParseResult {
  const BankSmsParseResult.accepted(this.candidate) : rejectionCode = null;
  const BankSmsParseResult.rejected(this.rejectionCode) : candidate = null;

  final BankSmsCandidate? candidate;
  final String? rejectionCode;
  bool get isAccepted => candidate != null;
}

class BankSmsParser {
  const BankSmsParser();

  BankSmsCandidate? parse(String message) => parseDetailed(message).candidate;

  /// Returns a stable, non-sensitive reason code when a message is skipped.
  /// The code is for review UI only; it does not imply bank-specific validation.
  BankSmsParseResult parseDetailed(String message) {
    final raw = message.trim();
    if (raw.isEmpty) return const BankSmsParseResult.rejected('empty_message');
    if (raw.length > 5000)
      return const BankSmsParseResult.rejected('message_too_long');

    final lower = raw.toLowerCase();
    // Reject messages that describe credentials, balances, bills, or failed
    // / reversed activity rather than a completed money movement.
    if (RegExp(
      r'\b(otp|one.time.password|verification code|available balance|avl\.?\s*bal|'
      r'closing balance|low balance|minimum balance|statement|emi due|bill due|'
      r'payment due|failed|declined|reversed|refund processed|will be debited)\b',
    ).hasMatch(lower)) {
      return const BankSmsParseResult.rejected('non_transaction_or_unsettled');
    }

    final debit = RegExp(
      r'\b(debited|debit(?:ed)?|spent|paid|purchase|withdrawn|withdrawal|sent|transferred\s+to|debit\s+txn)\b',
    ).hasMatch(lower);
    final credit = RegExp(
      r'\b(credited|credit(?:ed)?|received|deposited|deposit|refund(ed)?|cashback|credit\s+txn)\b',
    ).hasMatch(lower);
    if (debit == credit) {
      return const BankSmsParseResult.rejected(
          'ambiguous_transaction_direction');
    }

    // Prefer an amount explicitly tied to the transaction action. This avoids
    // accidentally selecting a later balance figure in common bank templates.
    final contextual = RegExp(
      r'\b(?:debited|credited|spent|paid|received|deposited|withdrawn|sent|debit|credit|withdrawal|deposit)'
      r'\b(?:\s+(?:with|by|of|for|amount(?:\s+of)?))?\s*'
      r'(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    ).firstMatch(raw);
    final amountMatch = contextual ??
        RegExp(
          r'(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)|'
          r'([0-9][0-9,]*(?:\.[0-9]{1,2})?)\s*(?:rs\.?|inr|₹)',
          caseSensitive: false,
        ).firstMatch(raw);
    if (amountMatch == null) {
      return const BankSmsParseResult.rejected('transaction_amount_not_found');
    }
    final amountText = (amountMatch.group(1) ?? amountMatch.group(2) ?? '')
        .replaceAll(',', '');
    final parts = amountText.split('.');
    final whole = int.tryParse(parts.first);
    if (whole == null || whole <= 0 || whole > (1 << 52)) {
      return const BankSmsParseResult.rejected('invalid_transaction_amount');
    }
    final fraction =
        parts.length == 1 ? 0 : int.tryParse(parts[1].padRight(2, '0'));
    if (fraction == null) {
      return const BankSmsParseResult.rejected('invalid_transaction_amount');
    }
    final minor = whole * 100 + fraction;
    if (minor <= 0) {
      return const BankSmsParseResult.rejected('invalid_transaction_amount');
    }

    final referenceMatch = RegExp(
      r'\b(?:upi\s*ref(?:erence)?|utr|rrn|ref(?:erence)?(?:\s*no)?)[\s:#-]*([a-z0-9]{6,30})\b',
      caseSensitive: false,
    ).firstMatch(raw);
    final senderMatch = RegExp(
      r'(?:^|\n)\s*(?:from|at)\s+([A-Z0-9_-]{2,20})\b',
    ).firstMatch(raw);
    final accountMatch = RegExp(
      r'\b(?:a/c|account|acct)\s*(?:no\.?)?\s*(?:xx|x|\*|ending)?\s*([0-9]{3,6})\b',
      caseSensitive: false,
    ).firstMatch(raw);
    final merchantMatch = RegExp(
      r'\b(?:to|at|towards)\s+([A-Za-z0-9 &._-]{2,40}?)(?:\s+(?:on|via|ref|upi|using|from)\b|[.,;\n]|$)',
      caseSensitive: false,
    ).firstMatch(raw);

    return BankSmsParseResult.accepted(BankSmsCandidate(
      amountMinor: minor,
      kind: debit ? 'expense' : 'income',
      rawMessage: raw,
      sender: senderMatch?.group(1),
      reference: referenceMatch?.group(1)?.toUpperCase(),
      merchant: merchantMatch?.group(1)?.trim(),
      accountSuffix: accountMatch?.group(1),
      suggestedLocalDateTime: _parseLocalDateTime(raw),
    ));
  }

  DateTime? _parseLocalDateTime(String raw) {
    int? year, month, day;
    final iso = RegExp(r'\b(20\d{2})-(\d{1,2})-(\d{1,2})\b').firstMatch(raw);
    if (iso != null) {
      year = int.tryParse(iso.group(1)!);
      month = int.tryParse(iso.group(2)!);
      day = int.tryParse(iso.group(3)!);
    } else {
      final numeric =
          RegExp(r'\b(\d{1,2})[/-](\d{1,2})[/-](20\d{2})\b').firstMatch(raw);
      if (numeric != null) {
        // Indian bank SMS commonly uses DD/MM/YYYY or DD-MM-YYYY.
        day = int.tryParse(numeric.group(1)!);
        month = int.tryParse(numeric.group(2)!);
        year = int.tryParse(numeric.group(3)!);
      } else {
        final named = RegExp(
          r'\b(\d{1,2})\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+(20\d{2})\b',
          caseSensitive: false,
        ).firstMatch(raw);
        if (named != null) {
          day = int.tryParse(named.group(1)!);
          year = int.tryParse(named.group(3)!);
          const months = {
            'jan': 1,
            'feb': 2,
            'mar': 3,
            'apr': 4,
            'may': 5,
            'jun': 6,
            'jul': 7,
            'aug': 8,
            'sep': 9,
            'oct': 10,
            'nov': 11,
            'dec': 12,
          };
          month = months[named.group(2)!.toLowerCase()];
        }
      }
    }
    if (year == null || month == null || day == null) return null;

    final time = RegExp(
      r'\b(?:at\s+)?(\d{1,2}):(\d{2})(?::\d{2})?\s*(am|pm)?\b',
      caseSensitive: false,
    ).firstMatch(raw);
    if (time == null) return null;
    var hour = int.tryParse(time.group(1)!);
    final minute = int.tryParse(time.group(2)!);
    if (hour == null || minute == null || minute > 59) return null;
    final meridiem = time.group(3)?.toLowerCase();
    if (meridiem != null) {
      if (hour < 1 || hour > 12) return null;
      if (meridiem == 'am') {
        hour = hour == 12 ? 0 : hour;
      } else {
        hour = hour == 12 ? 12 : hour + 12;
      }
    } else if (hour > 23) {
      return null;
    }

    final parsed = DateTime(year, month, day, hour, minute);
    // DateTime normalizes invalid dates (e.g. 31 February), so reject those.
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }
}
