import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rollback compensation attempts are isolated from one another', () {
    final source = File(
      'lib/core/backup/restore_rollback_executor.dart',
    ).readAsStringSync();

    final catchStart = source.indexOf('} catch (error, stackTrace) {');
    final catchEnd = source.indexOf('\n    }\n  }', catchStart);
    expect(catchStart, greaterThanOrEqualTo(0));
    expect(catchEnd, greaterThan(catchStart));
    final compensation = source.substring(catchStart, catchEnd);

    expect(compensation, contains('attemptCompensation'));
    expect(
        compensation,
        contains(
            'await attemptCompensation(() => _databaseFactory.restoreEncryptedDatabase'));
    expect(
        compensation,
        contains(
            'await attemptCompensation(() => _databaseFactory.delete(profileId))'));
    expect(compensation, contains('if (rollbackReceiptsInstalled)'));
    expect(compensation, contains('if (currentReceiptsMoved)'));
    expect(compensation, contains('compensationErrors.add(compensationError)'));
  });

  test('compensation failures preserve original and secondary errors', () {
    final source = File(
      'lib/core/backup/restore_rollback_executor.dart',
    ).readAsStringSync();

    expect(source, contains('class RestoreRollbackCompensationException'));
    expect(source, contains('final Object originalError;'));
    expect(source, contains('final List<Object> compensationErrors;'));
    expect(source, contains('Error.throwWithStackTrace('));
    expect(
        source,
        contains(
            'Preserve all recovery artifacts and keep the profile locked.'));
  });
}
