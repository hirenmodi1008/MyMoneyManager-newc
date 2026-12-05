# Milestone 154: Reversal Reference Integrity Audit

## Scope

Extend the read-only Financial Integrity Audit to detect invalid ownership and
orphaned references for ledger reversal transactions.

## Checks added

- Reports a reversed settlement when its reversal transaction is also linked
  as the original finance transaction of another ledger settlement. This
  protects the separation between reversal records and settlement originals.
- Reports any finance transaction using the `ledger-reversal:` reference
  prefix when no ledger settlement with the referenced ID exists.

Both findings are read-only and identify the affected settlement or
transaction ID. No records are changed or repaired automatically.

## Verification

SQLite fixture tests execute the actual SQL extracted from the Dart repository
source. Fixtures cover a reversal transaction reused as another settlement's
original transaction, a valid reversal reference, an orphan reference, and an
ordinary non-reversal reference.

These are SQL fixture/source tests, not execution of the Dart repository in a
Flutter runtime.

## Validation boundary

Flutter and Dart SDKs are unavailable in this environment. Flutter analyze,
Flutter tests, and application builds are not claimed.
