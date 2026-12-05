# Milestone 184: Transaction history multi-select and atomic bulk Bin action

## Included
- Long-press a transaction row to enter multi-select mode; tap rows or checkboxes to add/remove selection.
- Select all currently visible rows, clear selection, and see the selected count.
- Move selected transactions to Bin in one database transaction after an explicit confirmation.
- Filter changes clear selection so stale/off-screen rows cannot accidentally be included.
- Bulk action is capped at 500 IDs, de-duplicates IDs, verifies every selected row exists, and writes one audit event per moved transaction.
- Ledger settlement-linked transactions are protected by the same guard used by single-row soft delete. If any selected row is ledger-controlled, the transaction rolls back the whole batch.
- Existing single-row Bin action, search, account/category/currency/date/amount filters and keyset pagination remain available.
- Added Gujarati and Hindi translations for bulk-action labels.

## Safety
- This is a soft delete: rows move to Bin and are not permanently erased.
- The batch is atomic. It either moves all eligible selected rows or none.
- No transaction amounts, dates, accounts, currencies or categories are modified.
- Selection is limited to rows currently loaded in the visible history page set. "Select all visible" does not mean every matching row in the database.

## Verification
- Python tooling tests are run during packaging.
- Flutter/Dart analysis, Flutter tests, Android/iOS builds and device testing require the Flutter/Dart toolchain and are not claimed unless actually run.
