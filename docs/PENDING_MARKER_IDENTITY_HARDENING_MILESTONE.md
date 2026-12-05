# Pending Marker Identity Hardening Milestone

## Changes
- Pending marker inspection now validates the embedded profile ID as a bounded path-safe identifier before creating a `ProfileId`.
- Accepted characters are ASCII letters, digits, underscore, and hyphen; length is limited to 1–128 characters.
- Added tests for path-like (`../...`) and empty profile IDs.
- Invalid identities remain `unknown` and in manual-review status. No pending marker is promoted, modified, or deleted.

## Scope and limitations
- This is structural input validation only. It does not authenticate the marker, validate referenced artifact paths, compare pending and durable marker contents, or make an automatic recovery decision.
- Durable marker validation is unchanged in this milestone.
- Flutter format, analyzer, unit tests, builds, and device tests were not run because the Flutter SDK is unavailable.
