# Milestone 163: Ledger settlement account-balance impact reconciliation

## Scope

Extend the read-only Financial Integrity Audit to reconcile the account-balance
movement produced by ledger settlement lifecycle transactions.

## Check added

- `ledger_settlement_account_balance_impact_mismatch` groups settlement
  movements by account and currency.
- An active receivable settlement contributes a positive income movement.
- An active payable settlement contributes a negative expense movement.
- A reversed settlement contributes zero net movement because its original
  finance transaction and reversal transaction offset one another.
- The comparison uses non-deleted finance transactions, matching the account
  balance repository query, and does not add settlement rows a second time.

The check is an aggregate reconciliation. Existing per-settlement audits remain
responsible for validating original/reversal transaction identity, amount,
kind, account, currency, deletion state, and lifecycle timestamps.

## Safety

The audit is read-only. It does not modify transactions, settlements, opening
balances, or account balances. No schema migration or automatic repair is
performed. Results are grouped by account and currency; currencies are never
summed together.

## Verification

SQLite fixtures execute the exact SQL extracted from the Dart repository.
Fixtures cover active receivable movement, reversed payable net-zero movement,
amount mismatch, and account reassignment.

These are source/SQLite tests, not Flutter runtime, Android, or iOS device
tests.
