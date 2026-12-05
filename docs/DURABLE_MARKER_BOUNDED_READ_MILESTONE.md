# Durable Marker Bounded Read Milestone

## Changes
- Durable `.json` recovery markers now use a bounded read of at most 64 KiB + 1 detection byte.
- Oversized durable markers are rejected as invalid instead of being loaded without a size bound.
- UTF-8 decoding is strict; malformed byte sequences produce an invalid/manual-review marker result.
- Added tests for oversized durable marker input and invalid UTF-8.

## Security boundary
- The bounded read limits memory consumed by marker parsing. It does not authenticate marker contents or eliminate concurrent file replacement.
- No marker files are modified, promoted, or deleted by inspection.

## Validation status
- ZIP archive integrity checked.
- Flutter formatter, analyzer, unit tests, builds, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
