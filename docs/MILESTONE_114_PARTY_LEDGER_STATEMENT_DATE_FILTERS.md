# Milestone 114: Party Ledger Statement and Date Filters

## User-facing changes
- Tapping a party-wise summary opens that party's ledger statement.
- The statement combines original receivable/payable entries and recorded settlements in chronological order.
- Activity labels distinguish amount receivable, amount payable, received, and paid.
- Settlement rows show the linked account name when available, plus note and date.
- Users can view all-time activity or select a date range.
- The selected range is applied to both entry dates and settlement dates.

## Date and accounting behavior
- Date range selection uses local calendar dates; boundaries are converted to UTC to match the stored timestamp format.
- The end date is inclusive by querying up to, but not including, the next local midnight.
- Statement queries are scoped to one party in the active profile database.
- Entry amounts and settlement amounts are shown as separate events. The statement does not invent or net a running balance.
- Original entries and settlements are combined with `UNION ALL`, so distinct activity rows are preserved.

## Validation
- Party statement tests: 4 passed.
- Full Python tooling suite: 564 passed.
- Native C++ host tests: 14 passed.
- Flutter and Dart SDKs were unavailable, so Dart formatting, analyzer, Flutter tests, APK build, and device testing were not run.

## Scope
No database schema changes were required. Existing ledger settlement creation and party summary calculations are unchanged.
