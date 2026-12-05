import 'dart:io';

import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';

/// Acquires an OS-backed exclusive file lock for one profile.
///
/// Every component that can mutate that profile must cooperate by acquiring
/// this same lock. The lock file is intentionally persistent: deleting and
/// recreating a locked file can allow two processes to lock different inodes.
class ProfileMaintenanceFileLock {
  ProfileMaintenanceFileLock._({
    required this.profileId,
    required this.lockFile,
    required RandomAccessFile handle,
  }) : _handle = handle;

  final ProfileId profileId;
  final File lockFile;
  final RandomAccessFile _handle;
  bool _released = false;

  static Future<ProfileMaintenanceFileLock> acquire({
    required Directory lockDirectory,
    required ProfileId profileId,
  }) async {
    if (profileId.value == 'unknown' ||
        profileId.value.isEmpty ||
        profileId.value.contains('/') ||
        profileId.value.contains(r'\') ||
        profileId.value == '.' ||
        profileId.value == '..') {
      throw ArgumentError.value(
          profileId.value, 'profileId', 'Invalid profile ID.');
    }

    await lockDirectory.create(recursive: true);
    final root = p.normalize(lockDirectory.absolute.path);
    final lockFile =
        File(p.join(root, 'profile_${profileId.value}.maintenance.lock'));
    if (p.dirname(p.normalize(lockFile.path)) != root) {
      throw StateError(
          'Maintenance lock path escaped its configured directory.');
    }

    final handle = await lockFile.open(mode: FileMode.append);
    try {
      await handle.lock(FileLock.exclusive);
      return ProfileMaintenanceFileLock._(
        profileId: profileId,
        lockFile: lockFile,
        handle: handle,
      );
    } catch (_) {
      await handle.close();
      rethrow;
    }
  }

  bool get isReleased => _released;

  Future<void> release() async {
    if (_released) return;
    _released = true;
    try {
      await _handle.unlock();
    } finally {
      await _handle.close();
    }
  }
}
