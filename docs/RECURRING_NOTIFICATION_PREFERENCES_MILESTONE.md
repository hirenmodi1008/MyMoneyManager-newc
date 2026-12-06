# Recurring Notification Preferences

## Added

- Profile-scoped notification preference storage in finance schema v8.
- Reminder notification preference toggle (defaults OFF).
- Lead-time choices: due time, 5, 10, 15, 30, 60 minutes, or 1 day before.
- Optional daily reminder summary toggle (defaults OFF).
- Configurable daily summary time, defaulting to 09:00 local wall-clock time.
- Preferences entry point in the Recurring & Reminders app bar.
- Validation for supported lead times and 24-hour HH:mm summary time.
- Migration from schema v7 to v8 for existing profiles.

## Storage and safety

Preferences are stored inside the active profile's encrypted finance database, not in global/plaintext preferences. The repository checks the active profile ownership before access.

Both notification toggles default to OFF. These values are preferences only. They do not schedule OS notifications because the current supplied source snapshot does not include complete Android/iOS project configuration or a local notification plugin. The UI explicitly communicates this limitation.

## Tests added

Source-level tests cover schema creation/migration, profile-guarded persistence, preference controls, validation, and the no-scheduling disclaimer.

Flutter/Dart tests, analyzer, and Android/iOS builds have not been run because Flutter/Dart SDKs and complete native platform project files are unavailable in this environment.
