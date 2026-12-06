# Milestone 151: Financial Integrity Audit Duplicate Settlement Links

## Finding

The settlement edit/reversal guards added in Milestone 150 prevent unsafe changes
when multiple settlement rows point to the same finance transaction. However,
the read-only integrity audit did not yet report those pre-existing duplicate
references.

## Change

Added a fifth audit query:
`ledger_settlement_duplicate_transaction_reference`.

It reports every settlement row whose non-null `transaction_id` is also
referenced by another settlement. It includes active and reversed rows because
either form of duplicate reference is a data-integrity finding. Null references
are excluded here because the existing active-settlement mismatch audit already
reports missing linked transactions.

The audit remains read-only. It does not choose a canonical row, rewrite links,
delete records, or attempt repair.

## Verification

- Added SQLite fixture tests for two rows sharing one transaction, unique
  references, null references, and active/reversed duplicate pairs.
- Updated the audit query extractor to require five queries.
- The tests execute extracted SQL against SQLite fixtures and inspect source
  contracts; they do not execute the Dart repository in Flutter.

## Validation boundary

Flutter and Dart SDKs are not available in this environment, so Flutter
analyze, Flutter tests, and application builds are not claimed.
