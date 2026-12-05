# Milestone 164: Account Balance Input Validation

## Scope

Extend the read-only financial integrity audit to validate the stored values
that feed derived account balances. The account balance formula remains:

`opening balance + income - expense + transfer in - transfer out`.

## Checks added

- `account_opening_balance_value_invalid` detects a missing or non-integer
  opening balance in minor units and malformed account currency codes.
- `account_transaction_balance_contribution_invalid` detects active
  transactions with missing, non-integer, zero, or negative amounts,
  unsupported transaction kinds, or malformed currency codes. Soft-deleted
  transactions are intentionally excluded because account balance queries
  exclude them.

Existing checks continue to validate account references, transaction/account
currency agreement, transfer source and destination accounts, same-currency
transfers, and settlement-linked transaction balance impact. The audit does not
store or rewrite derived balances, and it does not combine currencies.

## Safety

Both checks are read-only. No schema migration, automatic correction, or
financial-record mutation is introduced. Negative opening balances remain
permitted because they can represent a legitimate starting liability.

## Verification

SQLite tests execute the exact SQL extracted from the Dart repository. Fixtures
cover valid integer minor-unit values, fractional values, null opening balance,
invalid currency, zero transaction amount, unsupported kind, and exclusion of
soft-deleted transactions. These are source/SQLite tests, not Flutter runtime,
Android, or iOS device tests.
