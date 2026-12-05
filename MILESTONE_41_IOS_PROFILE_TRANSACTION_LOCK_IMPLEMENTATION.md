# Milestone 41: iOS Profile-Scoped Native Transaction Lock

## Implemented in this milestone

The iOS `AppDelegate.swift` bridge now exposes the same two method-channel operations as Android:

- `acquireProfileReceiptsTransactionLock`
- `releaseProfileReceiptsTransactionLock`

Implementation behavior:
- Validates canonical UUIDv4 profile identifiers and generated transaction identifiers.
- Derives the lock filename from the profile identifier inside the app-private restore staging directory.
- Opens the lock file using `O_CREAT | O_RDWR | O_NOFOLLOW`.
- Uses `fstat` to require that the opened descriptor refers to a regular file.
- Uses non-blocking `flock(LOCK_EX | LOCK_NB)`.
- Retains the open file descriptor and lock in `AppDelegate` state across method-channel calls.
- Requires matching profile and transaction identifiers to release the lock.
- Synchronizes the staging directory after lock-file creation.
- Releases the descriptor and removes the in-memory handle on explicit release. Process termination closes the descriptor and releases the OS lock. The lock file itself is retained.

A Dart iOS client wrapper and identifier-validation tests were added. Android and iOS now use the same method names and argument keys for this lock primitive.

## Important boundary

This implements only the profile-scoped lock prerequisite. It is not the full receipts directory transaction.

Still missing:
- descriptor-relative no-follow traversal for canonical profile and staging roots
- native derivation and validation of canonical profile receipts paths
- same-filesystem/device identity verification
- atomic no-replace directory rename
- read-only interrupted directory transaction inspection
- parent-directory fsync after each directory rename
- complete cross-platform transaction orchestration

No directory promotion method has been added. No canonical receipt directory or database is changed. No journal is appended. No installation executor is enabled.

## Operational notes

The lock is advisory and process-held. The caller must release it in a `finally` path. If the process terminates, the operating system closes the descriptor and releases the lock. The persistent lock file is not deleted and does not prove that a lock is currently held.

The iOS implementation uses a process-local `NSLock` to protect the in-memory lock-handle map and `flock` to coordinate with other processes. This source has not been compiled or device-tested in this environment.

## Verification

- Source-contract checks and ZIP integrity checks are run for this package.
- Flutter/Dart tests, analyzer/formatter, Xcode/Swift compilation, iOS build, Android build, and device tests were not run because the required SDK/toolchains are unavailable here.
- Cross-process contention, duplicate calls, process-death recovery, crash injection, and power-loss behavior remain unverified.
- This milestone does not claim the full directory transaction is safe or executable.
