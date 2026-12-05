# Transaction Timestamp Explicit-Timezone Parsing Milestone

## Code changes
- Stored transaction timestamps are accepted for device-local display only when they contain an explicit timezone designator.
- UTC `Z` and numeric offsets such as `+05:30` are accepted.
- Timezone-free date-time strings and date-only strings are rejected instead of being silently interpreted using the current device timezone.
- Added regression coverage for timezone-free rejection and numeric-offset parsing.

## Rationale
A timestamp without an offset does not identify a unique instant. Interpreting it as local time can produce different results on devices configured to different timezones.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
