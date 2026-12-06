# Pending Marker Directory Entry Safety Milestone

## Changes
- Documented and tested the scanner's no-follow policy for symbolic links.
- Marker directory enumeration explicitly uses `followLinks: false` and accepts only regular `File` entries.
- Added a test that creates a symlink named like a pending marker and confirms the scanner does not follow it. The test skips where symbolic-link creation is unavailable.
- No marker file is promoted, rewritten, or deleted.

## Security boundary
- This protects against following a marker-file symlink during directory enumeration. It does not eliminate filesystem race conditions or protect against a privileged process replacing files concurrently.
- Flutter formatter, analyzer, unit tests, builds, and device tests were not run because the Flutter SDK is unavailable.

## Archive validation
- ZIP archive integrity checked after packaging.
