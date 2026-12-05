# Notification Database Migration Failure Recovery Milestone

## Added failure-recovery regression tests

The SQLite migration suite now checks transactional rollback around the
v9-to-v10 notification history table rebuild:

- If the row-copy statement fails after the replacement table is created,
  rollback retains the original v9 table and its history and removes the
  temporary replacement table.
- If execution fails after the original table is dropped but before the
  replacement table is renamed, rollback restores the original table and its
  history and removes the temporary replacement table.

Both tests use Python SQLite transactions and execute the actual create/copy
SQL extracted from `FinanceSchema.migrate`. They model the transactional
behavior expected from the database migration runner.

## Important boundary

The tests explicitly open and roll back SQLite transactions in Python. They do
not directly prove that the app's sqflite_sqlcipher migration callback always
runs under the same transaction semantics on Android and iOS. That requires
Flutter integration tests against the bundled SQLCipher plugin on target
platforms.
