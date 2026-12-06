# Profile Maintenance Coordinator Milestone

## Changes
- Added `ProfileMaintenanceCoordinator.cleanupVerifiedRollback`.
- The coordinator acquires the profile-specific OS file lock before invoking the existing verified cleanup executor.
- The lock is released in a `finally` block whether cleanup succeeds or throws.
- The profile ID used for locking comes from the inspected recovery marker, not a separately supplied caller string.

## Required integration
- Route all restore cleanup UI/actions through this coordinator rather than calling `VerifiedRestoreCleanupExecutor.cleanup` directly.
- Database writers, receipt writers, background jobs, migrations, profile deletion, restore, and other mutating operations must acquire the same profile lock.
- Keep the profile unavailable to user actions while maintenance is active.
- The underlying cleanup executor remains callable directly for internal/testing use; code review should prevent production UI from bypassing this coordinator.

## Safety boundary
- A lock coordinates only cooperating processes and code paths.
- It does not prove that every writer has adopted the lock and does not itself stop OS backup, native workers, or external file modification.
- Platform-specific lock semantics still require Android and iOS device tests.
- Multi-file cleanup remains non-atomic across process crashes.

## Validation status
- ZIP archive integrity checked.
- Flutter format, analyzer, unit tests, build, and device tests were not run because the Flutter SDK is unavailable.
