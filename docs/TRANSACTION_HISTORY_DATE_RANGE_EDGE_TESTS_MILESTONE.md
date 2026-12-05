# Transaction History Date Range Edge Tests Milestone

## Code changes
- Added tests for a start-only filter: dates before the start are excluded, while later dates remain included.
- Added tests for an end-only filter: the full end date is included and the next local midnight is excluded.
- Added calendar boundary tests covering leap day, month rollover, and year rollover.
- No UI behavior or date-range implementation was changed in this milestone; it strengthens regression coverage for the existing domain helper.

## Validation status
- Reviewed test expectations against the helper's inclusive-start/exclusive-next-day implementation.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
