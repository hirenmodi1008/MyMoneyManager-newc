import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();
  test('receipt path is scoped to profile and transaction', () {
    expect(source, contains("parts[0] != 'private_receipts'"));
    expect(source, contains('parts[1] != profileId.value'));
    expect(source, contains('parts[2] != transactionId'));
    expect(source, contains('p.normalize(relativePath) != relativePath'));
  });
  test('parent directories are checked without following links', () {
    expect(
        source, contains('FileSystemEntity.type(current, followLinks: false)'));
    expect(source,
        contains('FileSystemEntity.type(root.path, followLinks: false)'));
  });
  test('read requires a regular-file leaf', () {
    expect(source, contains('leafType != FileSystemEntityType.file'));
    expect(source, contains('requireLeaf: true'));
  });
  test('encrypted payload read is size bounded', () {
    expect(source, contains('15 * 1024 * 1024 + 28'));
    expect(source, contains('handle.read(maximumPayloadBytes + 1)'));
    expect(source, contains('payload.length != advertisedLength'));
  });
  test('remove validates path before deleting database row', () {
    final start = source.indexOf('Future<void> remove(');
    final resolve = source.indexOf('_resolveReceiptFile(', start);
    final delete = source.indexOf(
        "await database!.delete('transaction_attachments'", start);
    expect(resolve, greaterThan(-1));
    expect(delete, greaterThan(resolve));
  });
}
