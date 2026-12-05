# Milestone 185: Transaction history bulk category, selected CSV export and duplicate

## Included
- Bulk category assignment for selected income-only or expense-only rows. One category is selected from active categories of the matching transaction kind.
- Bulk category updates run in a single database transaction, capped at 500 unique IDs, and roll back if any selected row is missing, deleted, incompatible, or controlled by Ledger.
- Export selected loaded transactions to CSV using the platform file picker. The CSV includes transaction ID, type, UTC date, amount in minor units, currency, account IDs, destination account ID, category ID, note and counterparty. Values are CSV-escaped.
- Duplicate an active transaction after confirmation. The duplicate keeps amount, currency, date, accounts, category, note and counterparty, while receiving a new ID.
- Bank reference code is deliberately not copied because it identifies the original bank transaction and should not be reused.
- Ledger settlement-linked transactions cannot be duplicated through generic history actions.
- Gujarati and Hindi translations added for new actions and messages.

## Safety and scope
- Bulk category assignment does not include transfers and requires all selected transactions to have the same kind.
- Category assignment and duplication do not alter the original transaction.
- Bulk category update is atomic and audited per transaction.
- CSV export includes only selected rows currently loaded in transaction history. It does not silently export all database matches or older pages that have not been loaded.
- No automatic financial-data repair or cross-currency conversion is performed.

## Verification limits
- Python tooling tests are run during packaging.
- Flutter/Dart analysis, Flutter tests, Android/iOS builds and device testing require the Flutter/Dart toolchain and are not claimed unless actually run.
