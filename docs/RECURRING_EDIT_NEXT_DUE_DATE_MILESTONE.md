# Recurring Reminder Edit & Next Due Date Management

## Added

- Edit reminder title, amount, frequency, and next due date.
- Manually change the next due date from the reminder action menu.
- Advance the reminder to its next occurrence using its configured frequency.
- Daily and weekly advances use calendar-day arithmetic.
- Monthly advances clamp dates to the last valid day of the target month (for example, a 31st moves to the last day of a shorter month).
- Yearly advances clamp leap-day dates to the last valid day of February when needed.
- Delete now asks for confirmation and explains that only the reminder is removed.

## Important behavior

These actions update reminder metadata only. They do not create, edit, or delete financial transactions and do not change account balances. The user still records any actual income, expense, or transfer separately.

## Tests added

Source-level tests cover edit persistence, manual due-date changes, frequency-specific date advancement, and reminder-only behavior.

Flutter/Dart tests, analyzer, and Android/iOS builds have not been run because the SDKs are unavailable in this environment.
