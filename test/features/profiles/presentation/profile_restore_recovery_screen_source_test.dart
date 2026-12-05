import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recovery review screen is inspection-only', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('BackupRestoreCrashRecovery('));
    expect(source, contains('RestoreRecoveryDecisionPlanner()'));
    expect(source, contains('RestoreRecoveryChoice.keepCurrentGeneration'));
    expect(source, contains('RestoreRecoveryChoice.restorePreviousGeneration'));
    expect(source, contains('does not restore, delete, rename, or overwrite'));
    expect(source, contains('No recovery action is available'));
    expect(source, isNot(contains('RestoreRollbackExecutor(')));
  });

  test('profiles screen exposes recovery review navigation', () {
    final source = File(
      'lib/features/profiles/presentation/profiles_screen.dart',
    ).readAsStringSync();

    expect(source, contains("'/profiles/backup/recovery'"));
    expect(source, contains('Review interrupted restore'));
  });
}
