import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('receipt add rechecks active transaction inside database transaction',
      () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> add({');
    final end = source.indexOf('Future<Uint8List> read(', start);
    final method = source.substring(start, end);
    final transaction =
        method.indexOf('await database!.transaction((txn) async {');
    final revalidation = method.indexOf(
        "final activeTransaction = await txn.query(\n            'money_transactions'",
        transaction);
    final insert = method.indexOf(
        "await txn.insert('transaction_attachments'", transaction);
    expect(transaction, isNonNegative);
    expect(revalidation, greaterThan(transaction));
    expect(insert, greaterThan(revalidation));
  });

  test('inactive transaction aborts before attachment and audit inserts', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> add({');
    final end = source.indexOf('Future<Uint8List> read(', start);
    final method = source.substring(start, end);
    expect(method, contains("where: 'id = ? AND is_deleted = 0'"));
    final guard = method.indexOf('if (activeTransaction.isEmpty)');
    final failure = method.indexOf(
        "throw StateError('Active transaction no longer exists.')", guard);
    final attachment =
        method.indexOf("await txn.insert('transaction_attachments'", failure);
    final audit = method.indexOf("await txn.insert('audit_events'", attachment);
    expect(guard, isNonNegative);
    expect(failure, greaterThan(guard));
    expect(attachment, greaterThan(failure));
    expect(audit, greaterThan(attachment));
  });
}
