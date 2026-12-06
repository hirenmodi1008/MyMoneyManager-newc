# Restore Cleanup Exclusive Lock Milestone

## Changes
- Added `RestoreCleanupExclusiveGate`, a FIFO in-process async gate.
- `VerifiedRestoreCleanupExecutor` now routes cleanup through one executor-owned gate, preventing overlapping cleanup calls through that executor instance.
- Added tests for serialized concurrent calls and gate release after an exception.

## Critical boundary
- This is not a cross-isolate, cross-process, or OS-level lock.
- It does not stop SQLite/SQLCipher writers, receipt workers, background tasks, native code, or a second executor instance.
- Before calling cleanup, the app must acquire its profile-wide maintenance lock, lock the profile against user actions, pause background jobs, and stop all DB/receipt writers. The gate is only an additional safeguard.
- It does not make multi-file cleanup crash-atomic.

## Validation status
- ZIP archive integrity checked.
- Flutter formatting, analyzer, tests, build, and device tests were not run because the Flutter SDK is unavailable.
