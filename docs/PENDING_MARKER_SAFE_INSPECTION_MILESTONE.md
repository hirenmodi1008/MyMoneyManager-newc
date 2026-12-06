# Pending Marker Safe Inspection Milestone

## Changes
- Pending marker inspection now reads only a bounded JSON document (maximum 64 KiB).
- It checks version, status, embedded profile ID, and filename/profile-ID consistency.
- A matching profile ID can be shown to the recovery UI, but the pending item remains `pendingMarkerNeedsManualReview`.
- Untrusted journal/database/receipt paths inside pending JSON are never surfaced as trusted paths.
- Added tests for matching identity, mismatched filename identity, and oversized pending files.

## Safety boundary
- These checks are structural only. They do not authenticate the marker or its contents.
- Pending files are never promoted, merged, overwritten, or deleted automatically.
- A matching profile ID is not sufficient to authorize cleanup or restore.
- Preserve all recovery artifacts until manual inspection and live-profile authentication.

## Validation status
- ZIP archive integrity checked.
- Flutter formatting, analyzer, unit tests, build, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
