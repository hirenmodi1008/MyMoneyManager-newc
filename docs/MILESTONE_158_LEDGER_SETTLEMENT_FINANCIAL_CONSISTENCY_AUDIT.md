# Milestone 158: Ledger settlement financial consistency audit

## Scope

Extend the read-only Financial Integrity Audit with cross-record checks for
settlement account currency and the identity of the original finance
transaction linked to each settlement.

## Checks added

- `ledger_settlement_account_currency_mismatch`: reports a settlement with a
  non-null, existing account whose currency differs from its parent ledger
  entry currency. Legacy null account references remain outside this check.
- `ledger_settlement_transaction_reference_mismatch`: reports a missing
  original transaction or a linked transaction whose `reference_code` is not
  exactly `ledger:<settlement-id>`. The check includes active and reversed
  settlement rows.

Existing checks continue to validate settlement amount bounds, parent entry
and party references, account existence, original transaction amount/account/
currency/kind, duplicate transaction links, reversal transaction shape and
orphan reversal references.

No financial records are repaired, changed, deleted, or migrated.

## Verification

SQLite fixture tests execute the exact SQL extracted from the Dart repository.
Fixtures cover matching and mismatched currencies, legacy null account
references, correct and incorrect original transaction references, missing
linked transactions, and a transaction attached to the wrong settlement ID.

The source-contract test also verifies the audit query count was updated.

These are SQL/source tests, not Flutter runtime or device tests.

## Validation boundary

Flutter/Dart SDK and Android/iOS runtime builds are not claimed unless
separately executed in an environment with those SDKs and devices.
