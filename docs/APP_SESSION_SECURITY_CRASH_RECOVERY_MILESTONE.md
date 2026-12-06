# App Session Security & Crash Recovery Milestone

## Scope

This milestone hardens the boundary between app-session locking and profile database opening. It does not claim to implement operating-system process-crash recovery or prove Android/iOS lifecycle behavior; those require device execution.

## Changes

- Added a monotonically increasing lifecycle generation to `ProfileDatabaseSessionController`.
- Credential verification and key-envelope unwrapping are followed by a generation check. If a lock begins while either operation is pending, the open is rejected before the SQLCipher factory is called.
- A handle returned by the factory is closed if the session generation changed while the native open was pending.
- Concurrent `closeAll()` requests share one cleanup future. The session remains in closing state until that cleanup future settles.
- `AppSessionManager` coalesces repeated lifecycle lock notifications so overlapping `inactive` / `paused` / `detached` notifications do not start duplicate database cleanup.
- Added focused tests for lock during credential verification, lock during key-envelope unwrapping, late native-handle return after lock, and repeated lock notifications.

## Verification status

- Source changes and test files are included in the ZIP.
- ZIP archive integrity is checked separately.
- Flutter tests, formatter, analyzer, Android build, and iOS build were not executed because the Flutter/Dart SDK is unavailable in this environment.
