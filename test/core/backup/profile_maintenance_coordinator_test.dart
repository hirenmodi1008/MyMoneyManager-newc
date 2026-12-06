import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/profile_maintenance_coordinator.dart';
import 'package:my_money_manager/core/backup/profile_maintenance_file_lock.dart';
import 'package:my_money_manager/core/backup/restore_recovery_marker_reconciler.dart';
import 'package:my_money_manager/core/backup/restore_rollback_crypto_authenticator.dart';
import 'package:my_money_manager/core/backup/verified_restore_cleanup_executor.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  late Directory root;
  late Directory lockDirectory;
  late Directory stagingRoot;
  late Directory documentsDirectory;

  setUp(() async {
    root =
        await Directory.systemTemp.createTemp('mmm-maintenance-coordinator-');
    lockDirectory = Directory('${root.path}/locks');
    stagingRoot = Directory('${root.path}/staging');
    documentsDirectory = Directory('${root.path}/documents');
    await stagingRoot.create(recursive: true);
    await documentsDirectory.create(recursive: true);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('releases profile lock when cleanup rejects missing confirmation',
      () async {
    final profileId = ProfileId('profile-test');
    final executor = VerifiedRestoreCleanupExecutor(
      authenticator: RestoreRollbackCryptoAuthenticator(),
    );
    final coordinator = ProfileMaintenanceCoordinator(
      lockDirectory: lockDirectory,
      cleanupExecutor: executor,
    );
    final marker = RecoveryMarkerItem(
      profileId: profileId,
      status: RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup,
      markerPath: '${stagingRoot.path}/marker.json',
      originalJournalPath:
          '${stagingRoot.path}/restore_commit_${profileId.value}.json',
      preservedCurrentDatabasePath: null,
      preservedCurrentReceiptsPath: null,
      verifiedAttachmentCount: 0,
      verifiedTableCounts: const {},
      explanation: 'Test marker',
    );

    await expectLater(
      coordinator.cleanupVerifiedRollback(
        markerItem: marker,
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
        liveDatabasePath: '${root.path}/live.db',
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        userExplicitlyConfirmed: false,
      ),
      throwsStateError,
    );

    // If the coordinator leaked the OS lock on the exception path, this
    // second acquisition would remain blocked.
    final reacquired = await ProfileMaintenanceFileLock.acquire(
      lockDirectory: lockDirectory,
      profileId: profileId,
    );
    expect(reacquired.isReleased, isFalse);
    await reacquired.release();
  });

  test('locks are scoped independently by profile ID', () async {
    final personal = await ProfileMaintenanceFileLock.acquire(
      lockDirectory: lockDirectory,
      profileId: ProfileId('personal'),
    );
    final shop = await ProfileMaintenanceFileLock.acquire(
      lockDirectory: lockDirectory,
      profileId: ProfileId('shop'),
    );

    expect(personal.lockFile.path, isNot(shop.lockFile.path));
    await personal.release();
    await shop.release();
  });
}
