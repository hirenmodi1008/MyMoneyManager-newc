# Notification Settings UX milestone

## Delivered
- Added a dedicated Notification settings screen and route.
- Added a dashboard shortcut to open the settings screen.
- Shows device permission separately from the active profile's notification preferences.
- Loads and saves the existing per-profile settings: reminder enablement, lead time, daily summary enablement, and daily summary time.
- Requests OS permission only after a user action, when reminders are enabled and permission is absent.
- Reconciles the active profile after saving settings.
- Provides navigation to saved notification history/diagnostics and recurring rules.
- Keeps the existing recurring-screen preference dialog intact for compatibility.

## Safety and accuracy notes
- Preferences remain profile-scoped in the encrypted profile database.
- Device permission is not treated as proof of successful scheduling.
- Scheduling acceptance is not treated as proof that the OS displayed a notification.
- No transaction amounts, account names, or reminder titles are added to notification history.

## Verification
- Python source-level regression tests cover route registration, dashboard entry point, persisted preference fields, permission flow, and delivery wording.
- Flutter analyzer, Dart tests, APK build, and device tests require Flutter/Android/iOS toolchains, which are not installed in the current environment.
