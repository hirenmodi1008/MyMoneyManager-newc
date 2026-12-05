# Milestone 165: Transaction lifecycle safety and Bin usability

## Goal

Strengthen the everyday transaction lifecycle without allowing generic history
actions to break the person/company Ledger's linked financial movements.

## Ledger-linked mutation protection

- Added one repository guard that detects both the original finance transaction
  referenced by `ledger_settlements.transaction_id` and the generated reversal
  transaction identified by its `ledger-reversal:<settlement-id>` reference.
- `TransactionRepository.updateFinancialDetails` refuses generic financial
  edits to either linked row.
- `TransactionRepository.updateDetails` refuses generic amount/date/note edits
  to either linked row.
- `TransactionRepository.softDelete` refuses to move either linked row to Bin.
- The guard runs inside the same database transaction and before any mutation.
- The error directs users to manage the settlement from Ledger, where edit and
  reversal operations update both sides atomically.

## Bin / Trash improvements

- Deleted transaction search now runs in SQLite before the result limit.
- Search covers note, kind, amount, currency, source/destination account,
  category, counterparty, and reference code.
- The Bin shows the latest deletion timestamp from the transaction audit trail,
  not merely the original transaction date.
- Deleted rows are ordered by latest deletion time, with stable transaction
  date/creation/id tie-breakers. Legacy deleted rows without a soft-delete audit
  timestamp fall back to `updated_at`.
- The screen distinguishes an empty Bin from a search with no matches and lets
  the user clear the search.
- Search requests use a generation guard so a slower earlier query cannot
  overwrite newer search results.
- The Bin's transaction and deletion dates use the user's configured date
  display pattern.

## Preserved behavior

- Ordinary income, expense, and transfer transactions remain editable and can
  be moved to Bin using existing flows.
- Ledger settlement edits and reversals continue through `LedgerRepository`.
- Restore remains explicit and confirmed by the user.
- No schema migration, permanent deletion, or automatic data repair is
  performed.

## Verification

- Added source-contract tests confirming all generic mutation paths call the
  ledger-link guard before writing.
- Added SQLite tests that execute the exact guard SQL against original
  settlement transactions, generated reversal transactions, and unrelated
  ordinary transactions.
- Added SQLite tests that execute the exact Bin query for search fields,
  deleted-time ordering, active-row exclusion, and result limits.
- Full Python tooling suite: **801 tests passed**.
- Focused transaction/ledger regression suites: **24 tests passed**.
- The full Python tooling suite is run against the extracted delivery archive.
- These tests do not substitute for Dart/Flutter runtime tests, SQLCipher
  integration tests, Android/iOS builds, or device testing. Those still require
  a Flutter SDK and supported device environments.
