import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cleanup completion timestamp is exposed as parsed UTC metadata', () {
    final source = File(
      'lib/core/backup/restore_recovery_marker_reconciler.dart',
    ).readAsStringSync();

    expect(source, contains('final DateTime? cleanupCompletedAtUtc;'));
    expect(
        source,
        contains(
            "DateTime.parse(decoded['cleanup_completed_utc'] as String).toUtc()"));
  });

  test('screen displays cleanup timestamp and elapsed retention age', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('Cleanup completed (UTC):'));
    expect(source, contains('Elapsed since cleanup:'));
    expect(source, contains('String _elapsedSince('));
  });

  test('retention inventory does not invent an expiry period or add deletion',
      () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, isNot(contains('retentionDays =')));
    expect(source, isNot(contains('deletePreservedGeneration')));
    expect(source, contains('Preserved database:'));
    expect(source, contains('Preserved receipts:'));
  });
}
