# Recovery Cleanup Timestamp Year-Zero Validation Milestone

## Changes
- Explicitly rejects year `0000` in the persisted four-digit Gregorian UTC timestamp format.
- Avoids relying on Dart `DateTime`'s special handling of years 0 through 99 to decide whether year zero is valid.
- Adds a regression test for `0000-01-01T00:00:00Z`.

## Safety boundary
This is a narrow calendar-format validation rule. It does not authenticate the marker or prove cleanup artifacts were securely deleted.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
