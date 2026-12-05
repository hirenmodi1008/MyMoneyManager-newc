# Financial Data Integrity & Duplicate Transaction Protection

## Scope

This milestone strengthens transaction creation against repeated submissions while preserving the existing per-profile SQLCipher schema and balance calculation model.

## Changes

- `TransactionRepository.create` rejects an empty or whitespace-only transaction ID before opening a database transaction.
- Transaction creation checks for an existing transaction ID inside the same database transaction before validating related records or writing rows.
- A repeated ID produces a stable `StateError` (`Transaction ID already exists.`) and does not attempt either the transaction insert or its creation-audit insert.
- The `money_transactions.id` primary key remains the final database-level uniqueness constraint. The repository check improves domain-level behavior; it does not replace the constraint.
- Transaction creation now uses one UTC timestamp for the transaction's `created_at`, `updated_at`, and creation audit event's `occurred_at`.
- Soft-delete audit IDs use a microsecond timestamp suffix instead of `DateTime.hashCode`, avoiding reliance on a hash value for event identity.
- Tests cover duplicate-ID rejection and blank-ID rejection.

## Existing consistency behavior retained

Transaction creation, detail edits, restore, and soft-delete continue to perform the transaction-row mutation and corresponding audit-event insert inside `ProfileDatabaseHandle.transaction`. The database transaction remains responsible for committing both writes or rolling both back if an operation throws.

Account balances continue to be derived from non-deleted transaction rows and account opening balances. This milestone does not introduce cached balances or alter the financial formula. Transfers remain one transaction row with source and destination account references.

## Verification status

- Source-level checks and `git diff --check`: run as part of packaging.
- Flutter/Dart tests, analyzer, and formatter: not run because Flutter and Dart SDK executables are unavailable in this environment.
- SQLCipher integration, concurrent duplicate-submit behavior on actual Android/iOS devices, and forced-process-termination recovery still require runtime integration testing.

## Limitations

The duplicate check is based on the caller-provided transaction ID. It prevents repeated submissions that reuse the same ID. It does not infer that two different IDs with identical amount, date, account, and note represent the same real-world purchase. Such heuristic matching could incorrectly suppress legitimate transactions and is intentionally not added.
