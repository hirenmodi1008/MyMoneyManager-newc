# Recovery Cleanup Timestamp UTC Validation Milestone

## Changes
- Cleanup-completed markers now require `cleanup_completed_utc` to parse as a timestamp and end with an explicit `Z` UTC designator.
- Offset timestamps such as `+05:30` are rejected instead of being accepted under a field that promises UTC.
- The reconciler test fixture now includes the UTC timestamp emitted by the cleanup executor.
- Added a regression test for an offset timestamp without the required UTC suffix.

## Validation status
Source and test files were updated. ZIP integrity is checked after packaging. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
