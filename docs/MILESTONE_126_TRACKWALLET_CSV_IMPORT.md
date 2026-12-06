# Milestone 126: TrackWallet CSV Transaction Import

## Delivered

- Added CSV file selection from the device.
- Added a conservative, flexible parser for common transaction column names:
  - Date / Transaction Date / Occurred At / DateTime
  - Amount / Transaction Amount / Value
  - Type / Transaction Type / Kind
  - Description / Note / Merchant / Payee / Title
  - Account / Wallet
  - Category
  - Currency
- Supports quoted CSV fields, escaped quotes, UTF-8 BOM, common date forms, INR currency text, comma-separated amounts, and up to two decimal places.
- Enforces a 10 MB input limit and consistent column counts.
- Invalid rows are reported and skipped; import stops if no valid rows remain.
- Shows a preview, lets the user choose the destination account, and requires explicit confirmation.
- Matches category names when possible. It does not create missing accounts or categories.
- Uses the existing transaction repository and audit-event path.
- Skips exact duplicate matches within the selected account based on transaction kind, amount, local calendar date, and description.
- Reports added, skipped, and failed row counts.

## Compatibility limitation

The TrackWallet Android Google Play listing currently describes exporting transaction and account reports as PDF, not a documented CSV schema. The importer in this milestone accepts CSV files with recognizable columns. It does not parse TrackWallet PDF exports, and exact TrackWallet-specific CSV compatibility is not confirmed without a real export sample. See the Play Store listing: https://play.google.com/store/apps/details?id=pw.ninthfi.myincome.

A sample CSV header and rows are provided at `docs/trackwallet_import_template.csv`. This is the importer's example format, not a claim about TrackWallet's native export format.

## Import behavior and safeguards

- Import is user initiated and requires a final confirmation.
- Rows use the destination account selected by the user. Source account names are used only to suggest a matching destination when the file has one unique account name.
- Category names are matched by name and transaction type. Unmatched categories remain blank.
- Rows whose currency differs from the selected account currency are not imported.
- This phase imports income and expense rows only. Transfer rows need source and destination account mapping and are rejected unless they can be represented as income/expense.
- Existing transaction history is checked up to the repository's 5,000-row query limit for likely exact duplicates. This is a duplicate guard, not a cryptographic identity guarantee.
- The import is row-by-row, not all-or-nothing. The result reports partial failures.

## Validation

Source-contract tests cover supported headers, CSV quoting, bounds, row validation, type inference, confirmation, duplicate checks, repository integration, and navigation. Flutter/Dart formatting, analyzer, Flutter tests, Android/iOS builds, and device verification require a Flutter SDK and were not available in this environment.
