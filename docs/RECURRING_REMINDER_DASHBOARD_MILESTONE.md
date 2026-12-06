# Recurring Reminder Dashboard

## Added
- Summary counts for Upcoming, Overdue, and Paused reminders.
- Separate sections for Upcoming, Overdue, and Paused.
- Active reminders due today appear under Upcoming.
- Active reminders with a local calendar date before today appear under Overdue.
- Inactive reminders appear under Paused regardless of due date.
- Empty-state messages for each section.
- Existing Edit, Change next due date, Advance, Pause/Resume, and Delete actions remain on reminder cards.

## Date behavior
Stored timestamps are parsed and converted to local time before comparing calendar dates. The time of day is not used to classify a reminder as overdue. A reminder due earlier today remains Upcoming for the rest of the local day.

## Safety
This dashboard only displays and manages reminder records. It does not post transactions or change account balances.

## Tests
Source-level tests cover local date grouping, paused grouping, counts, empty states, and reminder actions.

Flutter/Dart tests, analyzer, and Android/iOS builds have not been run because Flutter and Dart SDKs are unavailable in this environment.
