import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/features/finance/data/bank_sms_parser.dart';

void main() {
  const parser = BankSmsParser();

  group('conservative Indian bank SMS template coverage', () {
    test('recognizes a debit transaction template using debit txn wording', () {
      final candidate = parser.parse(
        'Debit txn of INR 1,250.00 from A/c XX4321 to SHOP on 05/12/2026',
      );
      expect(candidate, isNotNull);
      expect(candidate!.kind, 'expense');
      expect(candidate.amountMinor, 125000);
    });

    test('recognizes a deposit template using deposit wording', () {
      final candidate =
          parser.parse('Deposit of Rs. 800.50 received in account XX1234');
      expect(candidate, isNotNull);
      expect(candidate!.kind, 'income');
      expect(candidate.amountMinor, 80050);
    });

    test('returns stable reason for OTP and balance notifications', () {
      final otp = parser.parseDetailed('Your OTP is 123456');
      final balance = parser.parseDetailed('Available balance INR 5,000');
      expect(otp.candidate, isNull);
      expect(otp.rejectionCode, 'non_transaction_or_unsettled');
      expect(balance.rejectionCode, 'non_transaction_or_unsettled');
    });

    test('returns reason when amount is missing or direction is ambiguous', () {
      expect(
        parser.parseDetailed('Your account has been updated').rejectionCode,
        'ambiguous_transaction_direction',
      );
      expect(
        parser.parseDetailed('Rs 100 transaction completed').rejectionCode,
        'ambiguous_transaction_direction',
      );
    });

    test('does not accept a debit signal without a currency amount', () {
      expect(
        parser.parseDetailed('A/c XX1234 debited successfully').rejectionCode,
        'transaction_amount_not_found',
      );
    });
  });

  group('Bank SMS date, time and account suggestions', () {
    test('extracts an Indian numeric date, 24-hour time and account suffix',
        () {
      final candidate = parser.parse(
        'INR 250.00 debited from A/c XX1234 on 05/12/2026 at 14:35. '
        'UPI Ref 123456789012',
      );

      expect(candidate, isNotNull);
      expect(candidate!.kind, 'expense');
      expect(candidate.amountMinor, 25000);
      expect(candidate.accountSuffix, '1234');
      expect(candidate.reference, '123456789012');
      expect(
        candidate.suggestedLocalDateTime,
        DateTime(2026, 12, 5, 14, 35),
      );
    });

    test('extracts a named month and 12-hour time', () {
      final candidate = parser.parse(
        'Rs 75.50 credited to account ending 5678 on 05 Dec 2026 at 2:15 PM',
      );

      expect(candidate, isNotNull);
      expect(candidate!.kind, 'income');
      expect(candidate.amountMinor, 7550);
      expect(candidate.accountSuffix, '5678');
      expect(
        candidate.suggestedLocalDateTime,
        DateTime(2026, 12, 5, 14, 15),
      );
    });

    test('does not invent a transaction date or time when either is absent',
        () {
      final candidate = parser.parse('Rs 100 debited from A/c XX1234');
      expect(candidate, isNotNull);
      expect(candidate!.suggestedLocalDateTime, isNull);
    });

    test('rejects impossible calendar dates instead of normalizing them', () {
      final candidate = parser.parse(
        'Rs 100 debited from A/c XX1234 on 31/02/2026 at 10:30',
      );
      expect(candidate, isNotNull);
      expect(candidate!.suggestedLocalDateTime, isNull);
    });
  });
}
