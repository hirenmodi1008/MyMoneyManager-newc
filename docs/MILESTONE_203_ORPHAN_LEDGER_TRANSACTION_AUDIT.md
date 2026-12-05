# Milestone 203: Orphan Ledger Settlement Transaction Audit

## Finding

The read-only financial integrity audit already checked that every settlement
points to a matching finance transaction. It did not report the reverse case:
a finance transaction could carry a `ledger:<settlement-id>` reference without
being the transaction linked by that settlement. Such a transaction could be
an orphan or a mismatched link and would not be visible from the settlement-
to-transaction direction alone.

## Change

Added the `orphan_ledger_settlement_transaction` audit finding. It scans
finance transactions with the reserved `ledger:` reference prefix and reports
any transaction that is not the exact `transaction_id` and settlement ID pair
recorded in `ledger_settlements`.

Ordinary references are ignored. A correctly linked transaction is ignored.
A wrong settlement suffix and a reference to a missing settlement are
reported. The audit remains read-only and does not repair or mutate records.

## Verification

- Added SQLite fixtures for a valid link, a mismatched settlement suffix, an
  orphan reference, and ordinary/empty references.
- Updated the source-level audit extractor from 28 to 29 query contracts.
- Focused financial-integrity tooling tests: 32 passed.
- Full Python tooling suite: see release verification results.

## Validation boundary

These tests execute extracted SQL against SQLite fixtures and inspect source
contracts. They do not execute the Dart repository through Flutter. Flutter
format, analyze, Dart tests, Android/iOS builds, and device tests remain
unverified while the SDK/platform toolchains are unavailable.
