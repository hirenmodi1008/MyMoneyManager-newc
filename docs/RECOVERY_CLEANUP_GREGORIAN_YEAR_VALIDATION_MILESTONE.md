# Recovery Cleanup Gregorian Year Validation Milestone

## Changes
- Replaced `DateTime.utc`-based calendar validation with direct Gregorian month/day validation.
- This avoids Dart's special constructor mapping for years 0000 through 0099, which otherwise misinterprets valid four-digit years such as 0001 and 0099.
- Preserves rejection of year 0000, invalid month/day/time components, and invalid leap days.
- Added acceptance tests for years 0001, 0004, 0099, and 0400, plus rejection of 0100-02-29.

## Safety boundary
This validates timestamp syntax and Gregorian calendar consistency only. It does not authenticate marker contents or prove that cleanup occurred.

## Validation status
Source and test changes were made, but Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment. ZIP integrity is checked separately.
