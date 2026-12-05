# Transaction Device-Local Date and Time Milestone

## Changes
- Transaction entry now exposes separate Date and Time pickers.
- The initial value is `DateTime.now()`, which uses the device local timezone.
- A **Use current date & time** action refreshes the selection from the device clock at the moment it is tapped.
- Date and time edits preserve the other component.
- Saving continues to convert the selected local `DateTime` to UTC ISO-8601 before writing `occurred_at`.
- The time picker uses Flutter `TimeOfDay.format(context)`, which follows the device/app locale conventions for 12-hour or 24-hour display.

## Important behavior
- The app does not hard-code `Asia/Kolkata`; it follows the device timezone. In India this normally resolves to IST.
- The stored UTC instant remains stable when display timezone or 12/24-hour preference changes.
- Dart `DateTime` stores the local/UTC mode and instant, but not an IANA timezone identifier. If future features need historical timezone identity, a timezone database/plugin will be required.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
