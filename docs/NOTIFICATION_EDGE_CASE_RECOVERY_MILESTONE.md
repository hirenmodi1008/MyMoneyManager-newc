# Notification Edge-Case Recovery Milestone

## Change

Profile cleanup performed during profile switching and explicit deactivation now
records privacy-safe cancellation outcomes in the in-memory notification
diagnostics stream. Both pending-notification lookup failures and individual
native cancellation failures are recorded without storing profile IDs,
notification IDs, payloads, or exception text.

## Safety behavior

- A profile switch still waits for old-profile cleanup before assigning the new
  active profile.
- If pending-ID lookup or cancellation fails, the operation is rethrown.
- The serialized runtime queue remains recoverable after the failed operation.
- A later activation/deactivation can retry cleanup. Native cancellation is
  expected to be idempotent for already-removed notification IDs.
- Locking continues to preserve generic scheduled notifications. This change
  does not cancel notifications on `suspendProfile`.

## Validation

The Python tooling suite includes source-contract tests for cleanup success and
failure diagnostics, retry signaling, and profile-switch ordering.

These tests do not execute Dart code or native notification APIs. Flutter,
Android SDK/ADB, and Xcode/CocoaPods are unavailable in this environment, so
Flutter analysis, Dart tests, APK/iOS builds, and physical-device delivery tests
remain outstanding.
