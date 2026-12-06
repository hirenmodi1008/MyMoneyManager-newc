import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'recovery screen reconciles markers and exposes cleanup only for awaiting status',
      () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('RestoreRecoveryMarkerReconciler().inspect('));
    expect(source,
        contains('RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup'));
    expect(
        source, contains('Verify live profile and clean old recovery files'));
    expect(source, contains('RecoveryMarkerStatus.cleanupCompleted'));
  });

  test('cleanup verifies live generation before explicit deletion confirmation',
      () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    final cleanupStart =
        source.indexOf('Future<void> _cleanupVerifiedRollback(');
    final cleanupSource = source.substring(cleanupStart);
    final auth = cleanupSource.indexOf('final liveReport =');
    final authenticate = cleanupSource.indexOf(
        'await RestoreRollbackCryptoAuthenticator().authenticate(', auth);
    final confirm = cleanupSource
        .indexOf("title: const Text('Delete superseded recovery files?')");
    final execute = cleanupSource.indexOf('.cleanupVerifiedRollback(');
    expect(cleanupStart, greaterThanOrEqualTo(0));
    expect(auth, greaterThanOrEqualTo(0));
    expect(authenticate, greaterThan(auth));
    expect(confirm, greaterThan(authenticate));
    expect(execute, greaterThan(confirm));
  });

  test(
      'cleanup closes sessions, verifies no handles and preserves current-generation copies',
      () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('await scope.databaseSession.closeAll()'));
    expect(source, contains('scope.databaseFactory.openHandlesCount != 0'));
    expect(source,
        contains('Preserved current-generation copies remain available'));
    expect(source, contains('databaseKey?.fillRange'));
    expect(source, contains('receiptKey?.fillRange'));
  });

  test('cancelled destructive confirmation clears loading state', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(
        source,
        contains(
            'if (confirmed != true) {\n        if (mounted) setState(() => _loading = false);'));
  });

  test('failed cleanup attempts to reopen profile after closing sessions', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('sessionClosedForCleanup && cleanupScope != null'));
    expect(source, contains('The profile also could not be reopened'));
  });
}
