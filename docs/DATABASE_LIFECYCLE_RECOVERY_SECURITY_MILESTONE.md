# Database Lifecycle & Recovery Security Milestone

## Scope

This milestone hardens SQLCipher database lifecycle behavior during app lock,
profile deletion, and concurrent open operations.

## Changes

- `SqlCipherProfileDatabaseFactory.closeAll()` now blocks new opens while it
  waits for in-flight opens to settle, then closes every registered handle.
- Concurrent `closeAll()` requests share one cleanup operation.
- A pending native open checks whether a close-all or profile mutation began
  before registering its handle. If so, the new connection is closed instead
  of being published to the app session.
- Profile deletion waits for a pending open, prevents another open for that
  profile during deletion, closes any registered handle, and only then deletes
  the encrypted database file.
- Database creation uses the same per-profile lifecycle guard and verifies and
  closes the created handle before returning.
- Added SQLCipher integration coverage for lock cleanup, reopen after lock,
  deletion of an open database, and deletion racing an in-flight open.

## Verification status

The ZIP archive is checked for structural integrity. Flutter/Dart execution,
formatting, static analysis, Android build, and iOS build require a Flutter SDK
and platform toolchains and are not claimed as passing in this environment.

## Security notes

The factory-level guards protect operations routed through this factory. They do
not replace repository/session-level authorization checks, OS-level file
protection, or a full crash-recovery strategy for power loss during filesystem
operations. Restore staging and rollback remain governed by the existing
restore coordinator and recovery marker implementation.
