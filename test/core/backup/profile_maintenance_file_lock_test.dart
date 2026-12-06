import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/profile_maintenance_file_lock.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mmm-profile-lock-');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('creates a stable per-profile lock file and releases idempotently',
      () async {
    final lock = await ProfileMaintenanceFileLock.acquire(
      lockDirectory: root,
      profileId: ProfileId('personal'),
    );

    expect(await lock.lockFile.exists(), isTrue);
    expect(lock.lockFile.path, endsWith('profile_personal.maintenance.lock'));
    expect(lock.isReleased, isFalse);

    await lock.release();
    await lock.release();

    expect(lock.isReleased, isTrue);
    // Keep the lock file in place to avoid inode replacement races.
    expect(await lock.lockFile.exists(), isTrue);
  });

  test('rejects path-like profile IDs', () async {
    await expectLater(
      ProfileMaintenanceFileLock.acquire(
        lockDirectory: root,
        profileId: ProfileId('../outside'),
      ),
      throwsArgumentError,
    );
  });
}
