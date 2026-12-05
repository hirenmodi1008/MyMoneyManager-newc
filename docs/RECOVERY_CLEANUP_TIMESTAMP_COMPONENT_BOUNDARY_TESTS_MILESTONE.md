# Recovery Cleanup Timestamp Component Boundary Tests Milestone

## Changes
Added a table-driven regression test for seven invalid UTC timestamp cases: a non-leap-year February 29, month 13, day 00, hour 24, minute 60, second 60, and seven fractional-second digits. Each case is checked through the durable recovery marker inspection path and must be classified as `markerInvalid`.

The existing valid leap-day test remains in place. No timestamp acceptance rules were loosened.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment. The new regression test is added but not executed.
