import 'dart:io';

import 'backup_restore_crash_recovery.dart';
import '../database/sqlcipher_profile_database_factory.dart';

abstract interface class RestorePendingJournalLookup {
  Future<List<RestoreRecoveryItem>> inspect({
    required Directory stagingRoot,
    required Directory documentsDirectory,
  });
}

class BackupRestorePendingJournalLookup implements RestorePendingJournalLookup {
  BackupRestorePendingJournalLookup(this.recovery);
  final BackupRestoreCrashRecovery recovery;

  @override
  Future<List<RestoreRecoveryItem>> inspect({
    required Directory stagingRoot,
    required Directory documentsDirectory,
  }) =>
      recovery.inspect(
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
      );
}

/// Read-only gate. Any pending or invalid restore journal blocks a new restore
/// until the separate recovery workflow has resolved it.
class RestoreRecoveryPreflightGuard {
  RestoreRecoveryPreflightGuard(this.lookup);
  final RestorePendingJournalLookup lookup;

  Future<void> ensureNoPendingRecovery({
    required Directory stagingRoot,
    required Directory documentsDirectory,
  }) async {
    final items = await lookup.inspect(
      stagingRoot: stagingRoot,
      documentsDirectory: documentsDirectory,
    );
    if (items.isNotEmpty) {
      final details = items
          .map((item) => '${item.profileId.value}: ${item.status.name}')
          .join('; ');
      throw StateError(
        'A previous restore recovery item needs review before another restore can start. $details',
      );
    }
  }
}
