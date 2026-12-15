import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_destructive_execution_gate.dart';

void main() {
  group('RestoreDestructiveExecutionGate', () {
    test('remains disabled until the cross-platform M210 gates pass', () {
      expect(RestoreDestructiveExecutionGate.enabled, isFalse);
      expect(
        RestoreDestructiveExecutionGate.requireEnabled,
        throwsA(isA<StateError>()),
      );
    });
  });
}
