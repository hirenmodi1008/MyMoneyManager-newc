# Milestone 124: Scheduled Backup Reminders

## Delivered

- Added profile-scoped weekly and monthly backup reminder schedules.
- Users choose the reminder time from the encrypted backup export screen.
- Uses the existing local notification gateway and asks for notification permission only after the user explicitly saves a reminder.
- Schedules a rolling set of 12 future reminders.
- Monthly dates clamp to the last valid day when the current day does not exist in a shorter month.
- Reminder settings are stored in the app documents directory, separately for each profile.
- The service stores only its own notification IDs and cancels only those IDs. It does not cancel recurring transaction reminders or daily summaries.
- Added a cancel-reminders action.
- Notification copy directs the user to open the app and create an encrypted backup.

## Important limitation

This is a scheduled reminder, not an automatic backup. It does not run the export coordinator, access the master password, create a `.mmbak` file, or upload to Google Drive in the background. The current export design requires an interactive master-password verification. This milestone deliberately does not persist the master password or backup password to enable unattended backup.

## Validation

Source-contract tests cover cadence, bounded scheduling, profile scoping, ownership of cancellation IDs, month-end handling, UI actions, and manual-only behavior. Flutter/Dart SDK, dependency resolution, analyzer, platform builds, and device notification delivery were unavailable and are not claimed as completed.
