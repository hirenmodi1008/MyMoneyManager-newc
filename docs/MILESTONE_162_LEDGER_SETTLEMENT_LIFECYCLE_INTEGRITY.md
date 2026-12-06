# Milestone 162: Ledger settlement lifecycle integrity

## Scope

Extend the read-only Financial Integrity Audit to verify the timestamp linkage
between a ledger settlement and the finance transactions created for its
lifecycle.

## Check added

- `ledger_settlement_lifecycle_timestamp_mismatch` reports a settlement when
  its original finance transaction is missing or its `occurred_at` timestamp
  differs from the settlement's `occurred_at`.
- For reversed settlements, it also requires a non-null `reversed_at`, exactly
  one finance transaction referenced by `ledger-reversal:<settlement-id>`,
  and a reversal transaction `occurred_at` equal to the settlement's
  `reversed_at`.

The existing audits continue to validate original transaction amount, kind,
account, currency, deletion state, reference identity, duplicate links,
reversal transaction amount/kind/account/currency, reversal reuse, and orphan
reversal references.

The timestamp rule reflects repository behavior: settlement creation and
editing write the same event timestamp to the settlement and its original
finance transaction; reversal writes the same operation timestamp to
`reversed_at` and the reversal finance transaction.

## Safety

The audit is read-only. It does not modify transactions, settlements,
account balances, or timestamps. No schema migration or automatic repair is
performed.

## Verification

SQLite fixtures execute the exact SQL extracted from the Dart repository.
Tests cover matching timestamps, mismatched original timestamps, mismatched
reversal timestamps, and valid active/reversed lifecycles.

These are source/SQLite tests, not Flutter runtime, Android, or iOS device
tests.
