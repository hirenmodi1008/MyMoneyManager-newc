import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_restore_integrity_verifier.dart';

void main() {
  group('Backup receipt relative path validation', () {
    test('accepts a normal nested receipt path', () {
      expect(
        () => validateBackupReceiptRelativePath('receipts/2026/receipt-a.enc'),
        returnsNormally,
      );
    });

    test('rejects an empty path', () {
      expect(
        () => validateBackupReceiptRelativePath(''),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects parent directory traversal', () {
      for (final path in [
        '../outside.enc',
        'receipts/../../outside.enc',
        'receipts/../outside.enc',
      ]) {
        expect(
          () => validateBackupReceiptRelativePath(path),
          throwsA(isA<StateError>()),
          reason: path,
        );
      }
    });

    test('rejects absolute and rooted paths', () {
      for (final path in [
        '/tmp/outside.enc',
        r'C:\temp\outside.enc',
      ]) {
        expect(
          () => validateBackupReceiptRelativePath(path),
          throwsA(isA<StateError>()),
          reason: path,
        );
      }
    });

    test('rejects backslash separators and empty or dot segments', () {
      for (final path in [
        r'receipts\receipt.enc',
        'receipts//receipt.enc',
        'receipts/./receipt.enc',
      ]) {
        expect(
          () => validateBackupReceiptRelativePath(path),
          throwsA(isA<StateError>()),
          reason: path,
        );
      }
    });
  });
}
