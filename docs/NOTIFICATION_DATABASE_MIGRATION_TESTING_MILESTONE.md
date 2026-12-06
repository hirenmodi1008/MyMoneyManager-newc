# Notification Database Migration Testing Milestone

## Added SQLite migration tests

A Python `sqlite3` regression suite extracts the actual SQL statements
from the Dart v9-to-v10 migration source and executes those statements against
an in-memory SQLite database.

Coverage:
- A representative v9 notification-operation table is populated with
  non-contiguous primary keys and history rows.
- The exact v10 create/copy statements are executed, followed by the same
  drop/rename operations used by the Dart migration.
- Tests assert all prior IDs, operation values, outcomes, timestamps and
  item counts survive the rebuild unchanged.
- A newly inserted `verify` row receives the next AUTOINCREMENT ID.
- The new CHECK constraints accept `verify` and reject unknown operations
  and outcomes.
- The migration is checked for being limited to the notification history table.

## Validation boundary

These tests execute the migration SQL extracted from the Dart source using
Python's SQLite engine. They do not execute the Dart migration method itself,
nor do they prove compatibility with every SQLite version bundled on Android
and iOS. The full Flutter/Dart test suite and migration tests on target devices
remain necessary. Flutter SDK, Android SDK/ADB, and Xcode/CocoaPods are not
available in this environment.
