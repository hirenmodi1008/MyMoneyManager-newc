# Transaction Timestamp Fractional Precision and Offset Equivalence Milestone

## Changes
- Added tests for accepted fractional-second precision from 1 through 6 digits.
- Added a rejection test for 7 fractional digits because Dart DateTime stores microsecond precision.
- Added a timezone equivalence test proving `2026-12-03T12:16:00Z` and `2026-12-03T17:46:00+05:30` resolve to the same instant.

## Scope
This milestone adds regression coverage only. It does not change timestamp parsing or storage behavior.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
