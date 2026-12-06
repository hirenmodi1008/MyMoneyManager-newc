# Milestone 143: Transaction history keyset pagination

## Delivered

- Replaced the transaction history screen's single 5,000-row load with an initial 200-row page.
- Added repository keyset pagination ordered by `occurred_at DESC`, `created_at DESC`, and `id DESC`.
- Added a complete-cursor guard and bounded page size (1 to 500 rows).
- Added a Load older transactions action that appends the next page without OFFSET.
- Existing search, kind, account, category, date, and amount filters continue to operate on all rows currently loaded in the screen. Load older pages to extend the searchable/filterable set. These filters are not yet executed across unloaded database rows; this is a deliberate remaining limitation, not a claim of global search.

## Validation boundary

Source-contract tests verify the query/cursor and UI wiring. They do not replace Dart analysis, Flutter widget tests, SQLite runtime tests, or device testing. Those require a Flutter/Dart environment and actual app runtime.
