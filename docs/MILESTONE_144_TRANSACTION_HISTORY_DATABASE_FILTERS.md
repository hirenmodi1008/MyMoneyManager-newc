# Milestone 144: Database-level transaction history filtering

## Delivered

- Added a parameterized SQLite query that applies transaction kind, source/destination account, category, local date range, minimum/maximum amount, and text search before pagination.
- Text search covers note, source account, destination account, category, kind, amount minor units, currency, reference code, and counterparty name.
- Uses keyset pagination with the existing deterministic descending order: occurred time, creation time, then ID.
- UI filter changes reload the first filtered page. Load older transactions continues from the final row of that filtered result set.
- Local date boundaries are converted to UTC using local midnight and the next local midnight, preserving daylight-saving day lengths where applicable.
- Invalid amount filters or a minimum greater than maximum return no results rather than silently ignoring invalid input.
- Request sequencing prevents a slower previous filter request from overwriting newer results.

## Validation boundary

Source-contract tests cover SQL predicates and UI wiring. Flutter/Dart SDK is required for analyzer, widget, SQLite runtime and device validation; those checks are not claimed here.
