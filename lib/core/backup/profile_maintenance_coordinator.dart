import 'dart:io';

import '../profiles/profile_id.dart';
import 'profile_maintenance_file_lock.dart';
import 'verified_restore_cleanup_executor.dart';
import 'restore_recovery_marker_reconciler.dart';

/// Runs destructive restore cleanup while holding the per-profile
/// maintenance lock. All other profile writers must use the same lock.
class ProfileMaintenanceCoordinator {
  ProfileMaintenanceCoordinator({
    required Directory lockDirectory,
    required VerifiedRestoreCleanupExecutor cleanupExecutor,
  })  : _lockDirectory = lockDirectory,
        _cleanupExecutor = cleanupExecutor;

  final Directory _lockDirectory;
  final VerifiedRestoreCleanupExecutor _cleanupExecutor;

  Future<VerifiedRestoreCleanupResult> cleanupVerifiedRollback({
    required RecoveryMarkerItem markerItem,
    required Directory stagingRoot,
    required Directory documentsDirectory,
    required String liveDatabasePath,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required bool userExplicitlyConfirmed,
  }) async {
    final lock = await ProfileMaintenanceFileLock.acquire(
      lockDirectory: _lockDirectory,
      profileId: markerItem.profileId,
    );
    try {
      return await _cleanupExecutor.cleanup(
        markerItem: markerItem,
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
        liveDatabasePath: liveDatabasePath,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
        userExplicitlyConfirmed: userExplicitlyConfirmed,
      );
    } finally {
      await lock.release();
    }
  }
}
