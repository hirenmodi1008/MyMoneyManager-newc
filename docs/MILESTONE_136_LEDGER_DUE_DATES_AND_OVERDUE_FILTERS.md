# Milestone 136: Ledger due dates and overdue tracking

## Included
- New ledger entries can optionally include a due date.
- The due date can be cleared before saving.
- Due dates use the existing ledger `due_date` database column; no schema migration is required.
- Ledger entries show the due date using the user's configured date format.
- A record is marked overdue only when it has a due date before the current local calendar day and a positive outstanding balance.
- Fully settled records are never marked overdue, even if their due date is in the past.
- Ledger entry filters: All, Outstanding, Overdue, and Settled.
- Existing party search is applied together with the selected status filter.

## Financial safety
- This milestone does not change entry amounts, settlement amounts, account balances, or linked finance transactions.
- A due date is a reminder/status field only. It does not automatically collect, pay, settle, or create a transaction.
- Entries without due dates are not classified as overdue.
- Partial settlements remain outstanding until the full amount is settled.

## Existing scope retained
- Party-wise receivable/payable summaries.
- Account-linked payment/receipt settlement transactions.
- Settlement history and party statements.
- CSV/PDF statement export.

## Validation
Source-contract tests verify optional due-date entry, clearing, date formatting, overdue rules, settled exclusion, and status filters. Flutter/Dart SDK is unavailable in this environment, so Flutter analysis, APK build, and real-device UI testing remain pending.
