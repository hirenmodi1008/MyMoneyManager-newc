# Recovery Marker Symlink Regression Tests Milestone

## Changes
Added regression coverage for the no-follow artifact checks in recovery-marker inspection:
- A symbolic link at the original restore-journal path must not count as a regular journal file.
- A symbolic link at the preserved receipt-directory path must not count as a real directory.
- Existing coverage also checks that a symlink at the preserved database path is not accepted.

The tests skip the symlink-specific assertion when the host platform refuses symlink creation.

## Safety boundary
These tests cover inspection behavior only. They do not eliminate time-of-check/time-of-use races or prove artifact contents are authentic.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
