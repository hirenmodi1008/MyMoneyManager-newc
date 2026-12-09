import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('restore commit journals authenticated generation before cleanup', () {
    final source = File(
      'lib/core/backup/backup_restore_commit_coordinator.dart',
    ).readAsStringSync();
    final marker = source.indexOf("'live_generation_authenticated'");
    final cleanup = source.indexOf('await rollbackReceipts.delete', marker);
    expect(marker, greaterThanOrEqualTo(0));
    expect(cleanup, greaterThan(marker));
    expect(
      source.substring(marker, cleanup),
      contains('liveGenerationAuthenticated = true;'),
    );
  });

  test('post-authentication cleanup errors bypass rollback', () {
    final source = File(
      'lib/core/backup/backup_restore_commit_coordinator.dart',
    ).readAsStringSync();
    final catchIndex = source.indexOf('} catch (error, stackTrace) {');
    final guard = source.indexOf(
      'if (liveGenerationAuthenticated) rethrow;',
      catchIndex,
    );
    final rollback = source.indexOf(
      '// Best-effort rollback for failures observed by this process.',
      guard,
    );
    expect(catchIndex, greaterThanOrEqualTo(0));
    expect(guard, greaterThan(catchIndex));
    expect(rollback, greaterThan(guard));
  });

  test('startup recovery recognizes the authenticated generation phase', () {
    final source = File(
      'lib/core/backup/backup_restore_crash_recovery.dart',
    ).readAsStringSync();
    expect(source, contains("'live_generation_authenticated'"));
    expect(source, contains('Do not roll back automatically'));
  });
}
