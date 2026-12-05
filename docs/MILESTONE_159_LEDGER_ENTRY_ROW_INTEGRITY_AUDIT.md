# Milestone 159: Ledger entry row integrity audit

## Scope

Extend the read-only Financial Integrity Audit with row-level ledger entry
validation and a party lifecycle reference check.

## Checks added

- `ledger_entry_amount_out_of_bounds`: reports NULL, zero, or negative ledger
  entry amounts. Valid amounts must be positive integer minor units.
- `ledger_entry_direction_invalid`: reports NULL or unsupported direction
  values. Only `receivable` and `payable` are accepted.
- `ledger_entry_currency_code_invalid`: reports NULL, empty, non-three-character,
  lowercase, or non-ASCII-uppercase currency values. This is a structural
  format check, not a claim that the code exists in an ISO currency registry.
- `ledger_entry_party_archived`: reports entries that still reference a party
  marked archived. It does not unarchive the party or change the entry.

The existing `ledger_settled_amount_out_of_bounds` check validates stored
settled amounts. Existing settlement-history aggregate checks continue to
compare the stored settled amount against non-reversed settlement rows and
identify aggregate overpayment.

No financial records are repaired, changed, deleted, or migrated.

## Verification

SQLite fixture tests execute the exact SQL extracted from the Dart repository.
Fixtures cover positive/zero/negative/null amounts, both valid directions and
invalid/null directions, valid and malformed currency-code shapes, and active
versus archived parties.

The audit source-contract test verifies the expanded query count.

These are SQL/source tests, not Flutter runtime or device tests.

## Validation boundary

Flutter/Dart SDK and Android/iOS runtime builds are not claimed unless
separately executed in an environment with those SDKs and devices.
