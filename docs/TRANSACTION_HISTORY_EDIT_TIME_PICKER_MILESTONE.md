# Transaction History Edit Time Picker Milestone

## Code changes
- Added a Time row to the Edit Transaction dialog, alongside the existing Date row.
- The selected time is displayed using Flutter locale formatting and the device's 12/24-hour preference.
- The time picker updates the transaction's local date/time using `TransactionTimestamp.combineLocalDateAndClock`.
- Nonexistent local wall-clock times are rejected with a user-facing message, and the previous value is retained.
- Saving continues through `TransactionTimestamp.toUtcIso8601`.

## Validation status
- Confirmed the edit dialog now exposes both date and time selection.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
