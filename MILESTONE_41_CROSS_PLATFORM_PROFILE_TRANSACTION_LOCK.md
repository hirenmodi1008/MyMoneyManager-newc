# Milestone 41: iOS Profile-Scoped Native Transaction Lock and Cross-Platform Parity

## Implemented

The iOS `AppDelegate.swift` now exposes the same method-channel operations as Android:

- `acquireProfileReceiptsTransactionLock`
- `releaseProfileReceiptsTransactionLock`

Both platform implementations use:
- Canonical UUIDv4 profile ID validation.
- Generated transaction identifier validation.
- A profile-derived lock filename inside the app-private restore staging directory.
- No-follow lock-file opening.
- A non-blocking exclusive OS lock.
- An in-memory handle retaining the descriptor/stream and lock across method-channel calls.
- Matching profile and transaction validation on release.
- Explicit release without deleting the persistent lock file.

### Android implementation

`MainActivity.kt` uses `O_NOFOLLOW`, verifies the opened lock descriptor is a regular file with `Os.fstat`, then retains a `FileChannel` lock in the activity process. It uses non-blocking `tryLock()`.

### iOS implementation

`AppDelegate.swift` uses `O_NOFOLLOW`, verifies the opened descriptor with `fstat`, then retains a `flock(LOCK_EX | LOCK_NB)` lock in AppDelegate state. An `NSLock` protects the in-memory lock-handle map.

Dart clients are present for Android and iOS and validate identifiers before method-channel calls. Both use identical method names and argument keys.

## Lock lifetime

The caller must release the lock in a `finally` path. If the app process terminates, the operating system closes the descriptor and releases the OS lock. The lock file remains on disk and does not indicate whether a lock is currently held.

The lock is advisory. It coordinates cooperating code paths using the same lock file. It does not itself authorize restore operations.

## Still missing before directory transaction execution

- Descriptor-relative no-follow traversal for canonical profile and staging roots.
- Native derivation and validation of the canonical profile receipts directory.
- Same-filesystem/device identity verification.
- Atomic no-replace directory rename for preservation and promotion.
- Read-only interrupted directory transaction inspection.
- Parent-directory fsync after each directory rename.
- A full native transaction coordinator that holds the lock across all steps and classifies every interruption state.

No directory promotion method has been added. No canonical receipt directory or database is changed. No journal is appended. No receipts installation executor is enabled.

## Verification boundary

- Source-contract checks and ZIP integrity checks were performed.
- Flutter/Dart tests, analyzer/formatter, Kotlin compilation, Xcode/Swift compilation, Android/iOS builds, and device tests were not run because the required SDK/toolchains are unavailable here.
- Cross-process contention, duplicate calls, process-death recovery, crash injection, and power-loss behavior remain unverified.
- This milestone does not claim the full directory transaction is safe or executable.
