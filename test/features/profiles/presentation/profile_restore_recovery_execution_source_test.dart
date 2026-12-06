import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'previous-generation recovery authenticates before confirmation and execution',
      () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    final authenticate = source.indexOf('authenticator.authenticate(');
    final confirm =
        source.indexOf("title: const Text('Restore previous generation?')");
    final execute = source.indexOf('RestoreRollbackExecutor(');
    expect(authenticate, greaterThanOrEqualTo(0));
    expect(confirm, greaterThan(authenticate));
    expect(execute, greaterThan(confirm));
  });

  test('recovery closes sessions and clears transient keys', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('await scope.databaseSession.closeAll()'));
    expect(source, contains('scope.databaseSession.openProfile('));
    expect(source, contains('databaseKey?.fillRange'));
    expect(source, contains('receiptKey?.fillRange'));
  });

  test('recovery requires explicit confirmation and journal reinspection', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('Restore previous generation'));
    expect(source, contains('userExplicitlyConfirmed: true'));
    expect(source,
        contains('final finalItems = await BackupRestoreCrashRecovery('));
  });
}
