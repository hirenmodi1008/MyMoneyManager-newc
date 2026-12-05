# Milestone 150: Ledger Settlement Reference Integrity

## Scope

Prevent one finance transaction from being silently treated as the backing
transaction for multiple ledger settlements during settlement edits or reversals.

## Finding and change

The settlement table stores `transaction_id`, but the schema does not enforce
uniqueness for that nullable reference. Normal repository creation generates a
new transaction for each settlement, but legacy data, imports, or corrupted
records can still contain duplicate references.

If two settlement rows point to one finance transaction, editing one row changes
the shared transaction for both. Reversing one row creates an opposite finance
transaction while the other row still points to the original. This breaks the
one-settlement-to-one-finance-transaction relationship.

`editSettlement` and `reverseSettlement` now query for another settlement row
that references the same finance transaction. If one exists, the operation is
blocked before any financial mutation.

No schema migration or automatic data repair is performed. Existing duplicate
references remain visible for a future integrity-audit remediation workflow.

## Verification

- Source-contract tests confirm both guards run before transaction mutation.
- SQLite fixtures confirm duplicate references are detected and independent
  references are not rejected.
- These tests do not execute Dart repository methods or Flutter runtime code.

## Validation boundary

Flutter/Dart SDK availability is checked separately. Without those SDKs,
Flutter analyze, Flutter tests, and app builds are not claimed.
