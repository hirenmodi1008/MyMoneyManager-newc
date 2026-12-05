# Milestone 197: Budget threshold notifications

## Product goal

Continue the complete offline-first Flutter Personal and Business Finance
Manager for Android and iOS. This milestone connects budget spending to the
profile's existing notification reconciliation system.

## User-visible behavior

- When notifications are enabled and device permission is granted, an active
  budget can trigger an alert at 80% of its limit and another at 100%.
- The lock-screen alert shows only the threshold and generic wording. Budget
  names, currency, spent amounts, and limits are not exposed in notification
  text or payload. Open the unlocked app to review the exact budget details.
- A category-specific budget counts only expenses assigned to that category.
  A budget without a category counts all expenses in its currency.
- Budgets are evaluated only while the current UTC instant is inside their
  configured period. The period end is exclusive.
- Income, transfers, deleted transactions, other currencies, archived budgets,
  and transactions outside the budget period do not count.
- The global notification enable switch and OS permission remain authoritative.

## Scheduling and duplicate protection

- Notification IDs are stable across app restarts and scoped to the profile,
  budget, period start, and threshold.
- Schema v16 adds `budget_notification_state` to each encrypted profile
  database. Its unique key prevents the same threshold from being queued twice
  for one budget period.
- State is persisted only after reconciliation confirms the notification is
  present in the OS pending-request list.
- Already-pending one-shot alerts are retained during later reconciliation
  without being rescheduled. Their threshold is rechecked against current
  spending; if a transaction is reversed or a limit change takes the budget
  below that threshold before delivery, the pending alert is cancelled.
  After the OS removes an alert following delivery, persisted state prevents
  it from being recreated.
- If notification permission is denied, no alert is marked as queued. A later
  permission grant can schedule the outstanding threshold alert.
- Archiving a budget or leaving its period removes its stale pending alert
  through the existing reconciliation process.

## Integration points

Budget threshold reconciliation runs after:
- Creating, editing, archiving, or restoring a budget.
- Saving a normal transaction or a quick-entry transaction.
- Moving one or multiple transactions to Bin.
- Completing TrackWallet CSV import.
- Committing reviewed Bank SMS import.

Notification refresh failures do not roll back already-committed financial
changes.

## Financial and privacy safety

- Alerts are based on recorded expense transactions only.
- No transaction is created or modified by the alert system.
- No account balance, ledger settlement, budget limit, or report is changed.
- Currency totals are never converted or mixed.
- Alert state and the underlying budget/transaction data remain within the
  active encrypted profile database.
- Each profile's notifications remain isolated.

## Verification

- Python tooling suite: 993 tests passed.
- SQLite execution checks cover fresh and v15-to-v16 alert-state DDL, unique
  threshold keys, valid threshold constraints, current-period selection,
  currency/category scoping, and exact 80%/100% boundaries.
- Dart regression tests added for planner timing, retained one-shot alerts,
  runtime acknowledgement after OS pending-state confirmation, denied
  permission behavior, and schema v16 migration.
- Dart/Flutter SDK is not installed in this environment. Dart formatting,
  analyzer, Flutter tests, Android/iOS builds, and real device notification
  delivery have not been run.
