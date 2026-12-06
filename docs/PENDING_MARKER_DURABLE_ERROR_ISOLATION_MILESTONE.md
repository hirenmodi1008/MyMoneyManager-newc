# Pending Marker Durable Error Isolation Milestone

## Changes
- Durable `.json` marker inspection is now isolated per file for `FileSystemException`.
- A filesystem error while inspecting one durable marker produces an invalid/manual-review result for that marker rather than aborting the entire directory scan.
- The fallback result exposes no profile identity, journal path, preserved artifact paths, or verification counts.
- Added a mixed-marker test confirming malformed durable marker content does not prevent a separate pending marker from being returned.

## Security boundary
- This does not make unreadable marker contents trustworthy or recoverable.
- The fallback is diagnostic and requires manual review.
- Unexpected non-filesystem programming errors are not swallowed.

## Validation status
- ZIP archive integrity checked.
- Flutter formatter, analyzer, unit tests, builds, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
