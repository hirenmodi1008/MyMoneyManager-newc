import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_filesystem_flutter_migration_plan.dart';

void main() {
  group('Restore filesystem Flutter migration plan', () {
    test('tracks every platform operation and keeps the parity bridge retired',
        () {
      final operations = RestoreFilesystemFlutterMigrationPlan.items
          .map((item) => item.operation)
          .toSet();

      expect(operations.length,
          RestoreFilesystemFlutterMigrationPlan.items.length);
      expect(operations, contains('createDurableTransactionJournal'));
      expect(operations, contains('appendDurableTransactionJournal'));
      expect(operations, contains('readDurableTransactionJournal'));
      expect(operations, contains('acquireProfileReceiptsTransactionLock'));
      expect(
        RestoreFilesystemFlutterMigrationPlan.retiredOperations
            .map((item) => item.operation),
        contains('inspectAndroidDocumentsDirectoryParity'),
      );
    });

    test('marks only implemented Dart-side operations as Flutter implemented',
        () {
      final implemented = RestoreFilesystemFlutterMigrationPlan
          .flutterImplementedOperations
          .map((item) => item.operation)
          .toSet();

      expect(
        implemented,
        containsAll(<String>[
          'validateGeneratedRestoreArtifactName',
          'copyAndHashVerifiedStagedFile',
        ]),
      );
      expect(
        RestoreFilesystemFlutterMigrationPlan.pendingNativeOperations,
        isNotEmpty,
      );
    });

    test('migration inventory cannot enable receipts directory transactions',
        () {
      expect(
        RestoreFilesystemFlutterMigrationPlan
            .mayExecuteReceiptsDirectoryTransaction,
        isFalse,
      );
    });
  });
}
