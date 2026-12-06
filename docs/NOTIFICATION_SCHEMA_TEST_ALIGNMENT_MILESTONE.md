# Notification Schema Test Alignment Milestone

## Issue corrected

The existing Flutter schema migration test still asserted schema version 7
and treated version 7 as the current version, although the application schema
had advanced to version 10. Those assertions would fail against the current
schema and could give misleading coverage of upgrades.

## Changes

- Updated the current schema version assertion to v10.
- Updated historical upgrade tests to migrate through v10 and expect metadata
  version 10.
- Added a focused v9-to-v10 migration test that checks the table rebuild
  statement order and metadata update.
- Updated the current-version no-op test to use 10 -> 10.
- Added Python source-contract checks to prevent these Flutter test assertions
  from becoming stale again.

## Validation boundary

Python tooling tests validate source alignment. They do not execute Dart
Flutter tests. The previous milestone's Python SQLite tests execute the
extracted v9-to-v10 SQL statements, but the Dart `FinanceSchema.migrate`
method still needs `flutter test` execution with the Flutter SDK installed.
