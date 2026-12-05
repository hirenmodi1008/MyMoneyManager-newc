# Milestone 171: TrackWallet Import Atomic Batch and Full-History Duplicate Guard

## Goal

Improve the existing TrackWallet-style CSV migration workflow without claiming
an undocumented TrackWallet export format. Preserve the existing explicit
preview and user-confirmation flow.

## Delivered

- `TransactionRepository.createMany` inserts a bounded batch in one database
  transaction. Each transaction still receives the same account, currency,
  category, transfer-shape, ID, and audit-event validation used by ordinary
  transaction creation.
- If any new row fails validation, uniqueness, foreign-key, or audit-event
  insertion, the database transaction rolls back all new rows in that batch.
- The ordinary single-row `create` API delegates to the same validation and
  insertion path, avoiding two implementations of transaction rules.
- TrackWallet CSV import now checks for duplicates in SQLite using account,
  kind, amount, and the full local-calendar-day UTC interval. It no longer
  relies on `TransactionRepository.list(limit: 5000)` and can find older
  matching records outside a recent in-memory page.
- Duplicate notes are compared after trimming and lowercasing. Duplicate
  candidates within the selected CSV are also skipped before the batch is
  written.
- All recognized, valid, non-duplicate rows are committed together. A
  currency mismatch aborts before writes. A failed batch leaves no newly
  imported transaction rows or corresponding audit events.
- CSV import is bounded to 5,000 data rows, matching the repository batch
  bound. Larger files must be split into smaller imports.
- The UI explains atomic batch behavior. Gujarati and Hindi translations are
  included.

## Import behavior boundaries

- CSV rows that fail parsing are still reported and excluded from the previewed
  valid-row batch. The atomic guarantee applies to the recognized valid rows
  the user confirms.
- The current import flow still maps the selected destination account to all
  imported rows. Transfer rows and multi-account source/destination mapping
  are not added in this milestone.
- The duplicate check is a conservative exact-match heuristic, not a globally
  unique identity. It uses account, kind, amount, local date, and normalized
  note. Two legitimate same-day transactions with identical values may be
  treated as duplicates.
- TrackWallet-specific PDF transaction parsing is not claimed. The actual PDF
  layout still requires a real export sample before a parser can be validated.

## Validation

- Python tooling/source-contract suite: 835 tests passed in the build
  environment, including SQLite fixtures for old-history duplicate lookup,
  local-day boundaries, and batch rollback.
- SQLite fixture tests verify that an older duplicate beyond 5,000 newer rows
  is found and that the local-day query includes the final instant while
  excluding the next midnight.
- ZIP integrity is verified separately when packaging.
- Flutter/Dart analyzer, Flutter tests, Android/iOS builds, and device import
  testing remain pending when the Flutter toolchain is unavailable.
