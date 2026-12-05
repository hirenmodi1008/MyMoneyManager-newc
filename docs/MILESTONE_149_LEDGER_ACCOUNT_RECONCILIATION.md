# Milestone 149: Ledger and Account Reconciliation Guard

## Scope

This milestone closes a reconciliation edge case in settlement reversal and adds
regression coverage for currency-separated balance calculations.

## Change

`LedgerRepository.reverseSettlement` now refuses to reverse a settlement when
its linked finance transaction is soft-deleted. A deleted transaction is excluded
from account balance calculations. Creating a new active opposite transaction
in that situation would introduce an incorrect balance movement. The user must
restore the linked transaction before reversing the settlement.

Existing checks for transaction kind, amount, account, and currency remain in
place and execute before any reversal transaction is inserted.

## Verification

- Added source-contract coverage for the deleted-transaction guard and the
  existing linked-transaction identity checks.
- Added SQLite fixture coverage demonstrating why a deleted original must not
  produce an active opposite transaction.
- Added a currency-grouped balance fixture confirming INR and USD totals remain
  separate.

These are Python/SQLite fixture and source-contract tests. They do not execute
the Dart repository implementation or prove Flutter runtime behavior.

## Known validation boundary

Flutter and Dart SDK availability must be checked separately. Without those SDKs,
`flutter analyze`, Flutter tests, and an application build cannot be claimed.
