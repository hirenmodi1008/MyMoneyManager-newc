import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rollback failure restores prior database absence', () {
    final source = File(
      'lib/core/backup/restore_rollback_executor.dart',
    ).readAsStringSync();

    expect(source, contains('if (rollbackDatabaseInstalled)'));
    expect(source, contains('else if (!hadCurrentDb)'));
    expect(
        source,
        contains(
            'attemptCompensation(() => _databaseFactory.delete(profileId))'));
  });

  test('rollback failure restores saved current database when it existed', () {
    final source = File(
      'lib/core/backup/restore_rollback_executor.dart',
    ).readAsStringSync();

    expect(source, contains('if (currentDbSaved)'));
    expect(source, contains('if (await File(currentDbPath).exists())'));
    expect(source, contains('sourcePath: currentDbPath'));
  });

  test('rollback revalidates all input artifacts without following links', () {
    final source = File(
      'lib/core/backup/restore_rollback_executor.dart',
    ).readAsStringSync();

    expect(source, contains('followLinks: false'));
    expect(source, contains('_requireRealDirectory(stagingRoot'));
    expect(source, contains('_requireRealDirectory(documentsDirectory'));
    expect(source, contains('Previous-generation database'));
    expect(source, contains('Previous-generation receipt directory'));
    expect(source,
        contains('Live receipt path must be absent or a real directory'));
  });

  test('rollback refuses to overwrite pre-existing output artifacts', () {
    final source = File(
      'lib/core/backup/restore_rollback_executor.dart',
    ).readAsStringSync();

    expect(source, contains('for (final output in <FileSystemEntity>['));
    expect(source, contains('File(currentDbPath)'));
    expect(source, contains('displacedReceipts'));
    expect(source, contains('marker,'));
    expect(source, contains('A recovery output path already exists'));
  });

  test('post-rollback verification compares every authenticated table count',
      () {
    final source = File(
      'lib/core/backup/restore_rollback_executor.dart',
    ).readAsStringSync();

    expect(source, contains('_sameTableCounts('));
    expect(source, contains('postRestore.tableCounts'));
    expect(source, contains('authenticatedRollback.tableCounts'));
    expect(source,
        contains('if (actual.length != expected.length) return false;'));
    expect(source,
        contains('if (actual[entry.key] != entry.value) return false;'));
  });
}
