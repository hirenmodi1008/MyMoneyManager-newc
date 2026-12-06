# Pending Marker Schema Validation Milestone

## Changes
- Tightened pending-marker structural inspection to require exactly three fields: `v`, `profile_id`, and `status`.
- The status must be a string and one of the two supported recovery states.
- Added tests rejecting extra fields (including an embedded journal path) and non-string status values.
- Invalid pending markers remain manual-review items; no path from pending JSON is exposed or acted upon.

## Security boundary
- This remains a structural check, not a cryptographic authenticity check.
- It does not compare the pending marker with its durable counterpart, promote either file, or delete either file.
- The bounded-size and path-safe profile-ID checks from the prior milestone remain in place.

## Validation status
- ZIP archive integrity checked.
- Flutter formatter, analyzer, tests, builds, and device tests were not run because the Flutter SDK is unavailable.
