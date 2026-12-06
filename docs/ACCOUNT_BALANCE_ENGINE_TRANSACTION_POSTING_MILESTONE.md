# Account Balance Engine & Transaction Posting

## Added
- Account balance model in integer minor units.
- Per-account current balance calculation:
  opening + income - expense + transfer-in - transfer-out.
- Balance breakdown includes opening balance, income, expense, transfer in,
  and transfer out.
- All-account balance listing.
- Transaction posting now runs in a SQL transaction.
- Validates source account exists, is active, and uses the transaction currency.
- Transfer validates destination account, active state, and same currency.
- Category validation checks existence, active state, and income/expense kind.
- Transaction create and audit event are committed together.
- Soft delete and audit event are committed together. Balance is recalculated from
  non-deleted transactions, so deleting a transaction reverses its balance effect.

## Financial rules
- Transfers do not affect income or expense totals.
- A transfer decreases the source account and increases the destination account
  by the same minor-unit amount.
- This first version supports same-currency transfers only.
- No floating-point arithmetic is used for money amounts.

## Limitations
- Balances are computed from opening balance and transaction rows, not maintained
  as a mutable cached balance. This avoids stale cached totals but may need indexed
  aggregation optimization as data grows.
- Negative balances are currently allowed; overdraft/insufficient-funds policy is
  not enforced.
- Multi-currency conversion, fees, split transactions, reconciliation adjustments,
  edit/reversal workflows and concurrency stress tests are not included.
- Existing schema-v1 upgrade limitations from the prior milestone remain.

## Validation
- ZIP integrity checked.
- Flutter SDK unavailable in this environment; analyzer, tests and device builds
  have not been run.
