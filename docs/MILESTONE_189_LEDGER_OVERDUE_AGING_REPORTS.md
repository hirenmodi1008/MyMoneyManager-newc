# Milestone 189: Ledger overdue aging reports

## Included
- Added a read-only `overdueEntryAging(asOf:)` repository query.
- Reports only entries with a non-null due date and a positive outstanding balance.
- Calculates outstanding as the recorded entry amount minus recorded settled amount.
- Converts stored due-date timestamps back to local time before comparing local calendar dates. The as-of date is also treated as a local calendar date.
- Classifies overdue items into mutually exclusive 1–30, 31–60, 61–90 and 90+ day buckets.
- Entries due today or in the future are not overdue. Entries without a due date are not assigned an invented due date and are omitted from aging.
- Added overdue collection/payment rows to the Ledger reports dialog and to the existing CSV export.
- Currency remains attached to each entry. No currency conversion or cross-currency totals are introduced.

## Interpretation and limitations
- Aging is based on the entry's due date and current outstanding amount, not the original invoice amount.
- Receivables are labelled `To collect`; payables are labelled `To pay`.
- This is an as-of-today view, not a historical as-of-date selector.
- The report is read-only and does not modify due dates, settlements, or balances.

## SDK verification
The Flutter/Dart setup and CI configuration from Milestone 187 remain included. Flutter and Dart executables are still unavailable in the current execution environment, so Dart formatting, Flutter analysis/tests and Android build could not be run here.
