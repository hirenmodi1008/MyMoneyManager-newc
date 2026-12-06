# Notification Reliability Regression Coverage Milestone

## Dart regression tests added

The coordinator test fake can now simulate:
- A plugin call that returns successfully but the pending-request read-back
  silently omits the requested notification.
- A native cancellation failure while pruning a stale notification.
- A persistent operation-journal write failure.

Assertions verify that silent schedule loss and cancellation failure do not
produce a successful reconciliation, and that journal storage failure is
reported in in-memory diagnostics without blocking successful scheduling and
pending-state verification.

A further test confirms that successful read-back verification is written as
a `verify:success` operation-journal event.

## Existing reliability coverage retained

The suite continues to cover permission denial, schedule-before-cancel
ordering, retry after scheduling failure, profile lifecycle behavior,
initialization retry/concurrency, and planner date/ID rules.

## Validation boundary

Python source-contract tests inspect that the Dart regression cases and schema
contracts are present. They do not execute Dart or SQLite migrations.
Flutter SDK, Android SDK/ADB, and Xcode/CocoaPods are unavailable in this
environment. Run `flutter test` and migration tests against an actual SQLite
profile database before treating these cases as executed.
