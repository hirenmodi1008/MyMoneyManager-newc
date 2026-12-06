# Milestone 196: Recurring dependency and notification safety

## Product goal

Continue the complete offline-first Flutter Personal and Business Finance
Manager for Android and iOS. This milestone hardens the relationship between
recurring reminders, accounts, categories, and OS notification scheduling.

## Issues addressed

An account or category could previously be archived while an active recurring
reminder still referenced it. The reminder could then remain visible and its
OS notification could continue to fire even though its linked finance setup
was no longer usable.

Legacy or imported data could also contain a recurring rule whose linked
account or category was already archived or mismatched.

## Changes

### Account lifecycle

- Account archive now runs inside a database transaction.
- Archiving is blocked while any active recurring rule uses the account as
  either its source or transfer destination.
- The user is told to pause or delete the affected reminders first.
- Existing transaction and ledger history is not modified.

### Category lifecycle

- Category archive is blocked while an active recurring rule references it.
- Existing transaction-history protection remains in place.
- The user must pause or delete the affected reminder before archiving the
  category.

### Recurring reminder resume

- Resuming a rule rechecks that its source account exists, is active, and uses
  the same currency as the rule.
- Transfer reminders also require an active destination account with matching
  currency.
- Income/expense reminders require an active category whose type matches the
  reminder.
- Invalid rules remain paused; the repository does not silently repair or
  rewrite their linked IDs.

### Notification reconciliation

- The active-profile notification snapshot now loads only recurring rules
  with valid account/category dependencies.
- Rules whose dependencies are invalid are omitted from the desired schedule.
- Existing pending notifications for those omitted rules are removed by the
  notification coordinator's normal stale-ID reconciliation.
- Profile isolation and the existing explicit notification-permission flow
  remain unchanged.
- The recurring screen continues to refresh the active profile's schedule
  after reminder edits, pause/resume, date changes, and deletion.

## Financial safety

- This milestone does not create, edit, delete, or post money transactions.
- It does not change account balances, ledger settlements, budgets, or reports.
- No recurring reminder automatically posts a transaction.
- No currency conversion or cross-currency total is introduced.
- No automatic data repair is performed.

## Verification

- Python tooling suite: 974 tests passed.
- SQLite regression coverage verifies the notification dependency query,
  including valid income/expense/transfer rules, paused rules, archived
  accounts, archived categories, and category-kind mismatches.
- Dart regression tests were added for account/category archive guards,
  resume validation, notification snapshot filtering, and reconciliation
  wiring. They have not been run in this workspace.
- Flutter/Dart SDK is unavailable here. Dart formatting, analyzer, Flutter
  tests, Android/iOS builds, and device-level notification delivery remain
  unverified.
