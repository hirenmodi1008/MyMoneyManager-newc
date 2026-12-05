# Milestone 112: Link Ledger Settlements to Cash and Bank Accounts

## User-facing change

Recording a partial or full ledger settlement now requires selecting an active Cash/Bank account whose currency matches the ledger entry. The user can also add an optional note.

A receivable settlement (money received) creates an `income` transaction. A payable settlement (money paid) creates an `expense` transaction. Both are written to the selected account, with the party name as counterparty and a ledger reference code.

The Ledger settlement history displays the account used for each payment or receipt.

## Consistency

Within one SQLite transaction, the repository:
1. Rechecks the outstanding ledger amount.
2. Verifies that the selected account exists, is active, and has the matching currency.
3. Creates the finance transaction and its audit event.
4. Creates the settlement history row linked to the account and transaction.
5. Updates the ledger entry's cumulative settled amount.

If any write fails, the transaction is rolled back, avoiding a settlement that updates the ledger without updating the account balance.

## Database

Finance schema advances from version 11 to 12. Fresh databases create nullable account and transaction foreign keys on settlement history. Existing profiles add the two nullable reference columns and an account/date index. Existing historical settlement rows remain unlinked because the old data does not identify which account was used; no account is guessed.

## Scope

This milestone does not change old historical balances or fabricate past account transactions. It links new settlements only. No Backup/Restore internals were changed.

## Validation

- Focused Python source-contract tests: 7/7 passed.
- Full Python tooling suite: 556/556 passed.
- Native C++ host tests: 14/14 passed.
- Flutter/Dart tests, analyzer, Android/iOS builds, and physical-device tests: not run because Flutter/Dart SDKs are unavailable in this environment.
