import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('preserved generation is authenticated with the profile keys', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('_authenticatePreservedGeneration('));
    expect(source, contains('scope.databaseKeyEnvelopes.unwrapDatabaseKey('));
    expect(source, contains('readStoredKeyForRestore()'));
    expect(source, contains('expectedProfileId: marker.profileId'));
    expect(source, contains('marker.preservedCurrentDatabasePath!'));
    expect(source, contains('marker.preservedCurrentReceiptsPath!'));
  });

  test('verification rechecks marker paths and rejects symlink artifacts', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(
        source,
        contains(
            'final freshMarkers = await RestoreRecoveryMarkerReconciler().inspect('));
    expect(source, contains('followLinks: false'));
    expect(source, contains('FileSystemEntityType.file'));
    expect(source, contains('FileSystemEntityType.directory'));
  });

  test('retention review does not delete preserved generation', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    final start =
        source.indexOf('Future<void> _authenticatePreservedGeneration(');
    final end = source.indexOf('Future<void> _cleanupVerifiedRollback(', start);
    final method = source.substring(start, end);

    expect(method, isNot(contains('.delete(')));
    expect(method, isNot(contains('.rename(')));
    expect(method, contains('databaseKey?.fillRange'));
    expect(method, contains('receiptKey?.fillRange'));
  });

  test(
      'marker card exposes retention verification and displays authenticated counts',
      () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('Authenticate preserved generation'));
    expect(source, contains('Authenticated receipts:'));
    expect(source, contains('The preserved generation is retained'));
  });
}
