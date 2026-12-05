# Database Transaction Safety & Write Consistency Milestone

## Problem addressed

The SQLCipher profile handle previously forwarded database calls directly to the native database object. A lifecycle lock could call `close()` while a repository transaction was still in progress. The SQLCipher plugin may serialize some operations internally, but the application layer did not explicitly guarantee that a transaction completed before the connection close was requested.

## Changes

- Added `ProfileDatabaseOperationGate`.
- Every public SQLCipher handle operation (integrity verification, insert, query, update, delete, execute, raw query, and transaction) now registers as an in-flight operation.
- When close begins, the gate rejects new operations.
- Close waits for all already-started operations, including the complete transaction callback, before closing the native database.
- Concurrent close requests share one close future.
- An operation failure still releases its in-flight slot in `finally`, so a failed write does not permanently block database cleanup.
- The existing session controller and app lock flow use the same handle `close()` path, so background lock and profile switching inherit this drain-before-close behavior.

## Transaction behavior

Repository transaction create/edit/delete/restore operations already group the data mutation and audit event inside a single database transaction. SQLCipher transaction rollback remains delegated to the SQLite/SQLCipher transaction API when the callback throws.

This milestone does not add an application-level duplicate-submit token. Database primary-key constraints continue to reject duplicate transaction IDs, and the surrounding transaction ensures the matching audit insert is not committed independently.

## Regression tests added

- Close waits while a database operation (representing a complete transaction) is in flight.
- New operations are rejected once close starts.
- Concurrent close requests invoke native close only once.
- Failed operations release the gate.
- Operations are rejected after close completes.

## Validation and limitations

- ZIP integrity and static source checks are run when packaging.
- Flutter/Dart SDK is not available in this environment; tests, analyzer, and formatter have not been executed.
- Real SQLCipher plugin behavior, transaction rollback under device interruption, and Android/iOS lifecycle behavior require Flutter integration tests and physical-device testing.
- An operating-system force-stop can terminate the process without waiting for Dart cleanup. SQLite/SQLCipher journaling remains responsible for database recovery after process termination.
