# Milestone 138: Ledger opening balance and running balance

## Included
- Party statement date ranges now calculate opening balances from entries and settlements before the selected start date.
- Opening balances are calculated independently for each currency and ledger direction (receivable/payable).
- Statement activity remains chronological.
- Each entry increases its direction-specific outstanding balance; each settlement reduces it.
- Every statement activity row receives a `running_balance_minor` value.
- The statement screen shows opening balances and the remaining balance after each activity.
- CSV exports include running balance in minor units and decimal display form.
- PDF statements include a dedicated remaining-balance column.

## Calculation rules
- Opening balance = eligible entries before the selected start date minus eligible settlements before that date.
- Entry activity adds its amount to the outstanding balance.
- Settlement activity subtracts its amount from the outstanding balance.
- Balances are never combined across currencies or between receivable and payable directions.
- When no start date is selected, opening balance is zero and the statement covers all available activity.
- The repository uses the same UTC date-boundary conversion already used by the existing statement date filter.

## Safety and scope
- Read-only reporting change. No transaction, settlement, account balance, or source ledger record is modified.
- Existing party/profile ownership checks remain in place.
- Existing CSV/PDF exports are extended with running-balance data.

## Validation
Source-contract tests verify the SQL cutoff rules, currency/direction separation, running-balance arithmetic, screen display, and export columns. Flutter/Dart SDK is unavailable in this environment, so Dart analyzer, Flutter tests, APK build, and real-device validation remain pending.
