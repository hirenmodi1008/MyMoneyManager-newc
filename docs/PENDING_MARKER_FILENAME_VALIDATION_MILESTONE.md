# Pending Marker Filename Validation Milestone

## Changes
- Pending marker filenames now require the exact structure `restore_recovery_<profile-id>_<token>.json.pending`.
- The embedded profile ID must match the filename.
- Recovery token must be 1–128 characters and contain only ASCII letters, digits, underscore, or hyphen.
- Added tests for an unsafe token and a missing token.
- Invalid files remain manual-review items. No marker is promoted, rewritten, or deleted.

## Security boundary
- Filename validation is structural only; it does not authenticate marker contents or the recovery token.
- The pending marker remains untrusted, and paths inside it are not exposed or acted upon.
- Flutter formatting, analyzer, tests, builds, and device tests were not run because the Flutter SDK is unavailable.

## Archive validation
- ZIP archive integrity was checked after packaging.
