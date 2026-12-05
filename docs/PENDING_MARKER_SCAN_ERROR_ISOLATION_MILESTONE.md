# Pending Marker Scan Error Isolation Milestone

## Changes
- Durable counterpart inspection now catches `FileSystemException` for an individual pending marker instead of aborting the complete directory scan.
- Added `durableCounterpartInspectionFailed` to the result model so callers can distinguish a confirmed missing/non-file counterpart from an inspection error.
- When inspection fails, the item remains manual-review-only and its explanation explicitly says counterpart state could not be established.
- Added a test confirming a directory at the `.json` counterpart path is not counted as a regular durable marker.

## Security boundary
- The failure flag is diagnostic, not proof of file absence or authenticity.
- The scanner does not modify, promote, overwrite, or delete marker files.
- This catch is limited to `FileSystemException`; unexpected programming errors are not silently swallowed.

## Validation status
- ZIP archive integrity checked.
- Flutter formatter, analyzer, unit tests, builds, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
