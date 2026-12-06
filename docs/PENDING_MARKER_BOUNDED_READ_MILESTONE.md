# Pending Marker Bounded Read Milestone

## Changes
- Replaced the separate file-length check plus unbounded `readAsString()` with a bounded read of at most 64 KiB + 1 byte.
- This closes the straightforward size-check/read race: if the pending marker grows after inspection begins, the reader still consumes no more than the configured bound plus one detection byte.
- UTF-8 decoding remains strict. Invalid byte sequences are caught by the existing safe-inspection fallback and remain manual-review items.
- Added a test for malformed UTF-8 input.

## Security boundary
- This does not authenticate the marker, prevent concurrent replacement of the file, or coordinate with other processes.
- Pending files remain read-only and are never promoted, rewritten, or deleted by this inspector.

## Validation status
- ZIP archive integrity checked.
- Flutter formatter, analyzer, unit tests, builds, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
