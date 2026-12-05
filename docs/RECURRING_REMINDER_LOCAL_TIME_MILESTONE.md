# Recurring Reminder Local Date & Time

## Added

- New recurring reminders can select a local date and a local time.
- Editing a reminder can change its local date and time.
- The Change next due date action now changes both date and time.
- Reminder cards display the due date and time using Flutter's localized date/time presentation.
- Advancing a reminder shows the next occurrence's date and time in its confirmation dialog.

## Storage

The UI collects a local wall-clock date/time. The existing repository continues converting the selected `DateTime` to UTC ISO-8601 before storing it. When displaying a reminder, the stored timestamp is parsed and converted back to local time.

## Important limitation

This milestone prepares reminder records with an explicit due time. It does not schedule operating-system notifications. The supplied project snapshot still has no Android manifest/Gradle configuration or iOS project files, and no local-notification plugin is configured. Native notification scheduling must wait until the complete platform project is available and can be built and tested.

## Tests added

Source-level tests cover date/time selection in create/edit/reschedule flows, local time display, and UTC persistence.

Flutter/Dart tests, analyzer, and Android/iOS builds have not been run because the SDKs/platform project files are unavailable in this environment.
