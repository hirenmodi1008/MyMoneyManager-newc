import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('attachment deletion and audit insertion share one transaction', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> remove(');
    final end = source.indexOf('/// Best-effort cleanup', start);
    final method = source.substring(start, end);
    final transaction = method.indexOf('database!.transaction((txn) async {');
    final deletion = method.indexOf(
        "txn.delete(\n        'transaction_attachments'", transaction);
    final audit = method.indexOf("txn.insert('audit_events'", transaction);
    final transactionEnd = method.indexOf('});', transaction);
    expect(transaction, isNonNegative);
    expect(deletion, greaterThan(transaction));
    expect(audit, greaterThan(deletion));
    expect(transactionEnd, greaterThan(audit));
  });

  test('receipt file cleanup occurs only after DB transaction succeeds', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> remove(');
    final end = source.indexOf('/// Best-effort cleanup', start);
    final method = source.substring(start, end);
    expect(method.indexOf('if (!removed) return;'),
        lessThan(method.indexOf('_bestEffortDeleteReceiptFile(file)')));
  });
}
