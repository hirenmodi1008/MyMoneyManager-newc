# Recurring Transactions & Reminders Milestone

## Included
- Profile-scoped `recurring_rules` table, schema version 5, and v4-to-v5 migration.
- Recurring rule repository with profile ownership checks and validation.
- UI to create, pause, resume, and delete income, expense, and transfer reminders.
- Daily, weekly, monthly, and yearly frequency choices.
- First reminder date and account selection.
- Dashboard shortcut and `/recurring` route.

## Safety behavior
- A recurring rule is a reminder only. It does not create or post a transaction.
- The user must review and manually create each transaction.
- Transfer reminders do not affect account balances or income/expense reports.
- Rules are stored in the active profile's encrypted database.

## Not included / not verified
- OS-level scheduled notifications and background scheduling are not wired yet.
- Automatic next-occurrence advancement is not implemented yet.
- Category and destination-account selection for recurring rules are not exposed in this UI.
- Flutter build, analyzer, and automated tests were not run because Flutter SDK is unavailable in this environment.
