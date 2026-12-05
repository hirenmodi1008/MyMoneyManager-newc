# Profile Maintenance File Lock Milestone

## Changes
- Added `ProfileMaintenanceFileLock`, an OS-backed exclusive file lock keyed by profile ID.
- The lock file is persistent and is not deleted on release, avoiding lock-file inode replacement races.
- Release is idempotent and closes the file handle even if unlock reports an error.
- Added tests for lock-file lifecycle and rejection of path-like profile IDs.

## Integration requirement
- This is a cooperative lock. Every writer, background task, migration, restore, cleanup, and profile mutation path must acquire the same per-profile lock before touching profile data.
- The app must hold the lock for the full maintenance operation and must also disable new profile writes while maintenance is active.
- The lock's exact cross-process behavior depends on the target platform/filesystem. Verify it on supported Android and iOS versions; do not assume cloud/network filesystems provide equivalent semantics.
- The existing in-process cleanup gate remains an additional guard, not a substitute for this lock.

## Validation status
- ZIP integrity checked.
- Flutter formatting, analyzer, tests, build, and device tests were not run because the Flutter SDK is unavailable.
