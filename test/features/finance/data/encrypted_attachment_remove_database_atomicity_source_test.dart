import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();
  final start = source.indexOf('Future<void> remove(');
  final end = source.indexOf('/// Best-effort cleanup', start);
  final removeBlock = source.substring(start, end);

  test('remove transaction revalidates the selected transaction and path', () {
    expect(
        removeBlock,
        contains(
          "where: 'id = ? AND transaction_id = ? AND encrypted_relative_path = ?',",
        ));
    expect(
        removeBlock,
        contains(
          'whereArgs: [attachmentId, transactionId, relative]',
        ));
  });

  test('stale row does not create audit event or delete the preflight file',
      () {
    expect(removeBlock, contains('if (deletedCount == 0) return false;'));
    expect(removeBlock, contains('if (!removed) return;'));
    expect(removeBlock.indexOf('if (!removed) return;'),
        lessThan(removeBlock.indexOf('_bestEffortDeleteReceiptFile(file)')));
  });
}
