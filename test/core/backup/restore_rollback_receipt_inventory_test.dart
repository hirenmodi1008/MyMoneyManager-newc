import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_rollback_receipt_inventory.dart';

void main() {
  group('rollback receipt inventory resource bounds', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('receipt-inventory-bounds-');
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    test('hashes receipts and produces a stable sorted inventory', () async {
      await File('${root.path}/z.receipt')
          .writeAsBytes(List<int>.filled(28, 7));
      await File('${root.path}/a.receipt')
          .writeAsBytes(List<int>.filled(32, 9));
      final builder = RestoreRollbackReceiptInventoryBuilder();

      final first = await builder.build(root);
      final second = await builder.build(root);

      expect(first.fileCount, 2);
      expect(first.totalBytes, 60);
      expect(first.records.map((record) => record.relativePath),
          ['a.receipt', 'z.receipt']);
      expect(await builder.matches(root, first), isTrue);
      expect(second.records.map((record) => record.sha256),
          first.records.map((record) => record.sha256));
    });

    test('rejects file count beyond configured limit', () async {
      await File('${root.path}/one').writeAsBytes(List<int>.filled(28, 1));
      await File('${root.path}/two').writeAsBytes(List<int>.filled(28, 2));
      final builder =
          RestoreRollbackReceiptInventoryBuilder(maximumFileCount: 1);

      await expectLater(builder.build(root), throwsStateError);
    });

    test('rejects aggregate size beyond configured limit', () async {
      await File('${root.path}/one').writeAsBytes(List<int>.filled(28, 1));
      await File('${root.path}/two').writeAsBytes(List<int>.filled(28, 2));
      final builder = RestoreRollbackReceiptInventoryBuilder(
        maximumFileBytes: 32,
        maximumTotalBytes: 40,
      );

      await expectLater(builder.build(root), throwsStateError);
    });

    test('rejects per-file size beyond configured limit', () async {
      await File('${root.path}/large').writeAsBytes(List<int>.filled(40, 3));
      final builder =
          RestoreRollbackReceiptInventoryBuilder(maximumFileBytes: 32);

      await expectLater(builder.build(root), throwsStateError);
    });

    test('rejects directory count beyond configured limit', () async {
      await Directory('${root.path}/one').create();
      await Directory('${root.path}/two').create();
      final builder = RestoreRollbackReceiptInventoryBuilder(
        maximumDirectoryCount: 1,
      );

      await expectLater(builder.build(root), throwsStateError);
    });

    test('rejects excessive nested directory depth', () async {
      final deep = Directory('${root.path}/a/b/c');
      await deep.create(recursive: true);
      await File('${deep.path}/receipt').writeAsBytes(List<int>.filled(28, 4));
      final builder = RestoreRollbackReceiptInventoryBuilder(
        maximumPathDepth: 2,
      );

      await expectLater(builder.build(root), throwsStateError);
    });

    test(
        'snapshots caller-owned expected records before asynchronous comparison',
        () async {
      final receipt = File('${root.path}/receipt');
      await receipt.writeAsBytes(List<int>.filled(28, 6));
      final builder = RestoreRollbackReceiptInventoryBuilder();
      final generated = await builder.build(root);
      final mutableRecords = generated.records.toList();
      final expected = RestoreReceiptInventory(
        fileCount: generated.fileCount,
        totalBytes: generated.totalBytes,
        records: mutableRecords,
      );

      final comparison = builder.matches(root, expected);
      mutableRecords.clear();

      expect(await comparison, isTrue);
    });

    test('rejects expected inventory with inconsistent aggregate metadata',
        () async {
      await File('${root.path}/receipt').writeAsBytes(List<int>.filled(28, 5));
      final builder = RestoreRollbackReceiptInventoryBuilder();
      final malformed = RestoreReceiptInventory(
        fileCount: 1,
        totalBytes: 29,
        records: [
          RestoreReceiptFileRecord(
            relativePath: 'receipt',
            length: 28,
            sha256: 'a' * 64,
          ),
        ],
      );

      expect(await builder.matches(root, malformed), isFalse);
    });

    test('rejects expected inventory with noncanonical digest', () async {
      await File('${root.path}/receipt').writeAsBytes(List<int>.filled(28, 5));
      final builder = RestoreRollbackReceiptInventoryBuilder();
      final malformed = RestoreReceiptInventory(
        fileCount: 1,
        totalBytes: 28,
        records: [
          RestoreReceiptFileRecord(
            relativePath: 'receipt',
            length: 28,
            sha256: 'A' * 64,
          ),
        ],
      );

      expect(await builder.matches(root, malformed), isFalse);
    });

    test('rejects expected inventory with duplicate or unsorted paths',
        () async {
      final builder = RestoreRollbackReceiptInventoryBuilder();
      final duplicate = RestoreReceiptInventory(
        fileCount: 2,
        totalBytes: 56,
        records: [
          RestoreReceiptFileRecord(
            relativePath: 'same',
            length: 28,
            sha256: 'a' * 64,
          ),
          RestoreReceiptFileRecord(
            relativePath: 'same',
            length: 28,
            sha256: 'b' * 64,
          ),
        ],
      );

      expect(await builder.matches(root, duplicate), isFalse);
    });

    test('rejects expected receipt paths containing a NUL character', () async {
      final builder = RestoreRollbackReceiptInventoryBuilder();
      final malformed = RestoreReceiptInventory(
        fileCount: 1,
        totalBytes: 28,
        records: [
          RestoreReceiptFileRecord(
            relativePath: 'receipt\u0000.hidden',
            length: 28,
            sha256: 'a' * 64,
          ),
        ],
      );

      expect(await builder.matches(root, malformed), isFalse);
    });

    test('rejects expected file path that is parent of another file path',
        () async {
      final builder = RestoreRollbackReceiptInventoryBuilder();
      final impossibleTree = RestoreReceiptInventory(
        fileCount: 2,
        totalBytes: 56,
        records: [
          RestoreReceiptFileRecord(
            relativePath: 'folder',
            length: 28,
            sha256: 'a' * 64,
          ),
          RestoreReceiptFileRecord(
            relativePath: 'folder/receipt',
            length: 28,
            sha256: 'b' * 64,
          ),
        ],
      );

      expect(await builder.matches(root, impossibleTree), isFalse);
    });

    test('rejects invalid resource limits', () {
      expect(
        () => RestoreRollbackReceiptInventoryBuilder(maximumFileCount: 0),
        throwsArgumentError,
      );
      expect(
        () => RestoreRollbackReceiptInventoryBuilder(maximumTotalBytes: 0),
        throwsArgumentError,
      );
      expect(
        () => RestoreRollbackReceiptInventoryBuilder(maximumDirectoryCount: -1),
        throwsArgumentError,
      );
      expect(
        () => RestoreRollbackReceiptInventoryBuilder(maximumPathDepth: 0),
        throwsArgumentError,
      );
    });
  });
}
