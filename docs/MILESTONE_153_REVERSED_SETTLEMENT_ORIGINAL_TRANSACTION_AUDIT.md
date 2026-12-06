# Milestone 153: Reversed Settlement Original Transaction Audit

## Scope

Extend the read-only Financial Integrity Audit to validate the original
finance transaction linked to a reversed ledger settlement. A reversal record
alone is not sufficient evidence that the original settlement link remains
intact.

## Check added

For every reversed settlement, the audit now requires its original linked
finance transaction to:
- exist and remain active (not soft-deleted);
- match the settlement amount;
- use the settlement account;
- use the ledger entry currency; and
- have kind `income` for a receivable entry or `expense` for a payable entry.

Missing transaction IDs and dangling transaction references are reported.
The finding identifies the settlement ID. The audit remains read-only and
performs no repair.

## Verification

SQLite fixture tests execute the actual SQL extracted from the Dart repository
source. They cover valid receivable and payable originals, a missing link,
a dangling reference, a soft-deleted original, and amount, account, currency,
and kind mismatches.

These are SQL fixture/source tests, not execution of the Dart repository in a
Flutter runtime.

## Validation boundary

Flutter and Dart SDKs are unavailable in this environment. Flutter analyze,
Flutter tests, and application builds are not claimed.
