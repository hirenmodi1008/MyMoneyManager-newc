# Milestone 152: Reversed Settlement Transaction Audit

## Scope

Extend the read-only Financial Integrity Audit to validate the finance-side
transaction created when a ledger settlement is reversed.

## Checks added

For each reversed settlement, the audit now requires:
- a non-null `reversed_at` timestamp;
- exactly one finance transaction whose reference code is
  `ledger-reversal:<settlement-id>`;
- that transaction to be active, and to match the settlement amount, account,
  and ledger currency;
- the reversal kind to be expense for a receivable entry, or income for a
  payable entry;
- no destination account or category on the reversal transaction.

The audit also flags an active settlement if a reversal transaction already
exists for it. This catches inconsistent status/reference combinations.

The audit reports the settlement ID and never edits or repairs data.

## Verification

SQLite fixture tests cover a valid reversal, missing reversal, soft-deleted
reversal, wrong reversal kind, duplicate reversal transactions, and an active
settlement with a reversal transaction. Tests extract and execute the actual
audit SQL from the Dart repository source.

These are SQL fixture/source tests, not execution of the Dart repository in a
Flutter runtime.

## Validation boundary

Flutter and Dart SDKs are unavailable in this environment. Flutter analyze,
Flutter tests, and application builds are not claimed.
