# Milestone 148: Ledger settlement atomicity and integrity

## Delivered

- Hardened `LedgerRepository.editSettlement` before it mutates any linked record.
- It now verifies that the linked finance transaction is active, has the expected income/expense kind, matches the settlement's previous amount, uses the same account, and has the same currency as the ledger entry.
- A mismatch blocks the edit before updates begin. This closes a consistency gap where an existing but unrelated or soft-deleted finance transaction could previously be edited through a settlement link.
- Added regression tests for multiple partial settlements, settlement edits, reversal accounting, repeated reversal protection, over-settlement rejection, currency validation, and rollback behavior when a mid-operation write fails.
- Added source-contract tests confirming settlement create/edit writes are grouped in database transactions.

## Test boundaries

- The SQLite tests simulate transaction/rollback and accounting outcomes against fixtures. They do not invoke Dart repository methods.
- Source-contract tests inspect the actual Dart repository implementation and verify transaction boundaries and guards.
- Flutter/Dart analyzer, app build, widget tests, SQLCipher runtime and device tests are not claimed because the SDK is unavailable.
