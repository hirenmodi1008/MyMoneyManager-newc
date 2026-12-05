import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('compensation intent is persisted before compensation starts', () {
    final source = File(
      'lib/core/backup/restore_rollback_executor.dart',
    ).readAsStringSync();
    final catchStart = source.indexOf('} catch (error, stackTrace) {');
    final operationStart = source.indexOf(
      'Future<void> attemptCompensation',
      catchStart,
    );
    expect(catchStart, greaterThanOrEqualTo(0));
    expect(operationStart, greaterThan(catchStart));
    final intent = source.substring(catchStart, operationStart);
    expect(intent,
        contains('restore_compensation_${profileId.value}_$token.json'));
    expect(intent, contains("'status': 'compensation_in_progress'"));
    expect(intent, contains('FileMode.writeOnlyExclusive'));
    expect(intent, contains('flush: true'));
  });

  test('startup reconciliation flags an interrupted compensation journal', () {
    final source = File(
      'lib/core/backup/restore_recovery_marker_reconciler.dart',
    ).readAsStringSync();
    expect(source, contains('restore_compensation_'));
    expect(source, contains('compensationNeedsManualReview'));
    expect(source, contains("'compensation_in_progress'"));
    expect(source, contains('64 * 1024 + 1'));
    expect(source, contains('Preserve all artifacts'));
  });
}
