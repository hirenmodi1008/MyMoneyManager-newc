# Notification settings and recurring integration milestone

## Delivered
- The recurring screen now opens the dedicated Notification Settings route instead of maintaining a second, separate preferences dialog.
- Returning from settings refreshes the recurring list and asks the active profile notification runtime to reconcile the schedule.
- The settings screen now saves preferences through `RecurringRepository.updateNotificationPreferences` rather than writing directly to the table.
- The repository's profile ownership guard and validation for supported lead times and `HH:mm` summary times therefore apply to the settings screen too.
- Existing recurring rule create/edit/date/advance/pause/resume/delete flows continue to call the screen refresh path, which reloads the active profile data and reconciles notifications.

## Verification
- Added source-level regression tests for the shared settings route, repository-backed preference persistence, profile guard/validation, and recurring mutation reconciliation.
- Full Python tooling suite can run without Flutter.
- Flutter analyzer, Dart tests, APK build, and physical-device notification tests still require Flutter and native platform toolchains.
