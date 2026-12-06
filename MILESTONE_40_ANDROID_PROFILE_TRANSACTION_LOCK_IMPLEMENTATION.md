# Milestone 40: Android Profile-Scoped Native Transaction Lock

## Implemented in this milestone

The Android `MainActivity.kt` bridge now exposes two methods:

- `acquireProfileReceiptsTransactionLock`
- `releaseProfileReceiptsTransactionLock`

The lock file is derived inside the app-private restore staging directory from a validated canonical UUIDv4 profile ID. The method channel accepts a generated transaction identifier, not an arbitrary path.

Implementation behavior:
- Rejects malformed profile and transaction identifiers.
- Rejects a lock-file entry that is not a regular file.
- Opens the lock file with `O_NOFOLLOW`.
- Uses a non-blocking `FileChannel.tryLock()` so a competing process fails closed instead of waiting indefinitely.
- Retains the open stream and OS lock in the Android activity process between acquire and release calls.
- Requires the matching profile and transaction identifier to release the lock.
- Synchronizes the staging directory after lock-file creation.
- The OS releases the file lock when the process exits; the persistent lock file itself is not deleted.

A Dart client wrapper was added. It validates identifiers before invoking the Android method channel and returns `false` if the native method is unavailable. The iOS bridge does not yet implement these method names, so this wrapper does not establish iOS parity.

## Important boundary

This is one prerequisite primitive, not the full receipts directory transaction API.

Not implemented:
- descriptor-relative no-follow traversal for both roots and all path components
- canonical profile receipts directory derivation and identity verification in native code
- same-filesystem/device identity validation
- atomic no-replace directory rename
- read-only interrupted directory transaction inspection
- parent-directory synchronization after each of the two directory renames
- iOS equivalent lock session

No directory promotion method has been added. No canonical receipt directory or database is changed. No journal is appended. No installation executor is enabled.

## Lock lifetime and operational notes

The lock remains held until the matching release method succeeds or the Android process exits. A caller must ensure release is attempted in a `finally` path. If the process exits unexpectedly, the kernel releases the advisory file lock. The lock file is intentionally retained and must not be treated as proof that a lock is currently held.

The lock is profile-scoped, so two transaction identifiers for the same profile contend on the same lock file. The Dart identifier validation is not an authorization check; higher-level approval and journal binding checks remain mandatory.

## Verification

- Source-contract checks and ZIP integrity checks are run for this package.
- Flutter/Dart tests, Dart analyzer/formatter, Kotlin compilation, Android build, iOS build, and device tests were not run because the relevant SDK/toolchains are unavailable here.
- Concurrency, process-death, lock-reacquisition, crash-injection, and power-loss behavior remain unverified.
- This milestone does not claim the full directory transaction is safe or executable.
