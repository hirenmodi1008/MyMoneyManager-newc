# Transaction Device Timezone Offset Display Milestone

## Code changes
- Added a helper that formats the UTC offset for the selected device-local transaction date/time.
- The transaction entry screen now displays the offset below its date/time controls, for example `UTC+05:30`.
- The offset is calculated from the selected date/time, not assumed from the user's country. This matters in regions with seasonal clock changes.
- Added tests for a zero offset and for formatting the runtime device offset.

## Important distinction
A UTC offset is not an IANA timezone identifier. Dart `DateTime` exposes the device offset for a date/time but does not retain the device's timezone database name in this implementation.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
