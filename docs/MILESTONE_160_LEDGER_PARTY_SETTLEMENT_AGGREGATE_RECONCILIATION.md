# Milestone 160: Ledger party settlement aggregate reconciliation

## Scope

Extend the read-only Financial Integrity Audit with a party-level reconciliation
between stored ledger-entry settled amounts and the underlying non-reversed
settlement history.

## Checks added

- `ledger_party_settlement_aggregate_mismatch`: groups ledger entries by party,
  currency, and direction. It independently totals `ledger_entries.settled_minor`
  and non-reversed `ledger_settlements.amount_minor`, then reports the party ID
  when those totals differ. Currency and direction are kept as separate groups
  so amounts in different currencies or receivable/payable directions are never
  netted against each other.

The reconciliation query uses separate aggregates before joining them, avoiding
row multiplication when an entry has multiple settlements. Reversed settlements
are excluded. Orphan settlement rows remain covered by the existing missing-parent
check.

- `ledger_party_settlement_aggregate_overpayment`: reports a party when its
  active settlement history exceeds the sum of its ledger entry amounts within
  the same currency and direction. This aggregate check complements the existing
  per-entry overpayment check and does not net currencies or receivable/payable
  directions against each other.

Existing per-entry settled-total and overpayment checks remain in place; these
are additional party-level reconciliation layers.

No financial records are repaired, changed, deleted, or migrated.

## Verification

SQLite fixture tests execute the exact SQL extracted from the Dart repository.
Fixtures cover matching multi-entry totals, mismatched totals in both
reconciliation directions, multiple settlements per entry, reversed rows,
aggregate overpayment, and separation by currency and direction.

These are SQL/source tests, not Flutter runtime or device tests.

## Validation boundary

Flutter/Dart SDK and Android/iOS runtime builds are not claimed unless
separately executed in an environment with those SDKs and devices.
