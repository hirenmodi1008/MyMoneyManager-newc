# Transaction Locale-Aware Time Display Milestone

## Code change
- Transaction entry time subtitle now formats through `MaterialLocalizations.formatTimeOfDay`.
- The formatter receives the device/app `MediaQuery.alwaysUse24HourFormat` preference.
- This keeps the selected transaction time display aligned with the active locale and the device's 12/24-hour setting.
- The selected time and UTC persistence conversion are unchanged.

## Validation status
- Confirmed the previous direct `TimeOfDay.format(context)` call was replaced.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
