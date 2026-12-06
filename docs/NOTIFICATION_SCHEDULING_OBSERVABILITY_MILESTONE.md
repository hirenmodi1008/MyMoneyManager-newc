# Notification Scheduling Observability Milestone

## Change

The notification operation history now records an explicit `verify` event
after the coordinator reads the profile-scoped pending notification IDs back
from the local-notifications plugin.

- `success`: the pending IDs match the planner's expected IDs.
- `failed`: expected IDs are missing or unexpected profile-owned IDs remain.
- The event's item count is the number of expected scheduled IDs.
- A failed verification also fails the overall reconciliation, preserving the
  existing retry path.

The in-memory diagnostics screen labels this as **Verify scheduled state**.
The persistent profile journal stores the same operation and outcome.

## Database migration

Profile database schema version advances from 9 to 10. SQLite cannot modify
the existing operation CHECK constraint in place, so migration 10 rebuilds
only `notification_operation_log`, copies all existing rows and IDs, then
renames the new table. The existing 200-row retention policy remains intact.
Newly created databases use the updated operation constraint directly.

## Privacy and interpretation

The event stores only operation, outcome, UTC timestamp, and item count. It
does not store profile IDs, notification IDs, reminder IDs, titles, payloads,
financial values, or exception messages.

A successful verification confirms the plugin's pending-request list at that
moment. It is not proof that Android or iOS displayed the notification or will
deliver it at the requested time.

## Validation

Python source-contract tests cover the schema migration, preservation of old
rows, verification event recording, UI labeling, and bounded retention.
Flutter SDK, Android SDK/ADB, and Xcode/CocoaPods are unavailable here, so Dart
tests, Flutter analysis, platform builds, and physical-device delivery tests
remain outstanding.
