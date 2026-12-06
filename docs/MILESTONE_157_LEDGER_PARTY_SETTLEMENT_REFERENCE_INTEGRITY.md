# Milestone 157: Ledger, party and settlement reference integrity

## Scope

Extend the read-only Financial Integrity Audit to validate the reference chain
between ledger entries, parties and settlements, plus settlement account links.

## Checks added

- `ledger_entry_party_missing`: reports a ledger entry whose `party_id` does
  not resolve to an existing ledger party.
- `ledger_settlement_party_missing`: reports a settlement whose existing
  parent ledger entry points to a missing party. The finding is attached to
  the settlement ID so the affected settlement is directly identifiable.
- `ledger_settlement_account_missing`: reports a non-null settlement
  `account_id` that does not resolve to an account. Legacy null account
  references remain allowed and are not reported.

The existing Milestone 156 `ledger_settlement_entry_missing` check continues
to detect settlements whose parent ledger entry is missing. The new party
check intentionally joins to the existing parent entry because the
missing-parent condition is independently reported by that existing check.

No records are changed, repaired, deleted, or migrated.

## Verification

SQLite fixture tests cover valid and missing party references, settlement
parent party references, missing settlement accounts, and legacy null
settlement account references. The tests execute the audit SQL extracted from
the Dart repository source.

These tests validate SQL behavior and source contracts. They do not execute
the Dart repository in a Flutter runtime.

## Validation boundary

Flutter/Dart SDK availability is checked separately. Without those SDKs,
Flutter analyze, Flutter tests, and application builds are not claimed.
