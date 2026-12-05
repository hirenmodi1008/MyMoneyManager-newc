# Milestone 161: Ledger opening and running balance reconciliation

## Scope

Harden the existing party statement timeline and add SQLite regression coverage
for opening-balance and running-balance reconciliation. The implementation
continues to treat amounts as integer minor units and keeps each currency and
ledger direction independent.

## Change

Party statement activity now has a deterministic tie-breaker when an entry and
a settlement share the exact same timestamp: the ledger entry is listed first,
then settlements, then the stable source ID. This prevents a temporary negative
running balance caused only by lexical ID ordering when both events have the
same timestamp. Chronological ordering remains the primary sort.

No stored balance is introduced. Opening and running balances remain derived
read-only projections from ledger entries and non-reversed settlement history.

## Regression coverage

SQLite tests extract and execute the production opening-balance and
party-statement SQL. Coverage includes currency/direction separation, prior
settlements reducing opening balance, cutoff behavior, reversed settlement
exclusion, deterministic same-timestamp ordering, and opening-plus-period-
activity reconciliation.

## Safety

No financial record, settlement, account balance, or persisted amount is
modified. No schema migration or automatic repair is performed.

## Validation boundary

Python/SQLite tests validate the SQL and source contracts. They do not execute
Flutter/Dart runtime code or prove Android/iOS device behavior. Flutter analyzer,
Flutter tests, and platform builds must be run separately with the required SDKs.
