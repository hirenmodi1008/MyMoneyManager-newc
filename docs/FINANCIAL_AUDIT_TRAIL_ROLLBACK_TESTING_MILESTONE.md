# Financial Audit Trail Verification & Transaction Rollback Testing

## Scope

This milestone adds fault-injection tests around transaction mutations and their paired audit events. It does not change the finance schema or production transaction repository behavior.

## Failure scenarios covered

The transaction repository already performs each of these operations inside `ProfileDatabaseHandle.transaction`:

- Create a transaction, then insert its `created` audit event.
- Update transaction details, then insert a `details_updated` audit event.
- Soft-delete a transaction, then insert a `soft_deleted` audit event.
- Restore a transaction, then insert a `restored` audit event.

The test fake now models transaction rollback by snapshotting its in-memory rows and write logs before invoking the callback. If the callback throws, it restores the snapshots. An audit-insert failure is injected after the transaction mutation has been attempted.

The new tests verify that an audit insert failure leaves no partial transaction write visible for create, and restores the original transaction fields/deleted flag for edit, soft-delete, and restore.

## Important test boundary

These are repository-level fault-injection tests using a transactional fake. They verify that the repository keeps the paired writes inside one transaction callback and that the expected rollback behavior is required by the database-handle contract.

They do **not** prove that the native SQLite/SQLCipher plugin performs rollback correctly on every Android/iOS device or under process termination. That still requires running the existing SQLCipher integration tests against the real plugin and device-level interruption testing.

## Verification status

- Source-level inspection confirms all four mutations pair their transaction write with an audit insert inside `database.transaction`.
- The new fault-injection tests are added to `test/features/finance/data/transaction_repository_validation_test.dart`.
- Flutter/Dart SDK was unavailable in the build environment, so `flutter test`, `dart analyze`, and platform builds were not run.
