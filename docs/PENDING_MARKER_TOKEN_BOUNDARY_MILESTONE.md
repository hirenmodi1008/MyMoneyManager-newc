# Pending Marker Token Boundary Milestone

## Changes
- Added boundary coverage for the pending-marker filename recovery token.
- A token of exactly 128 permitted characters is accepted by structural inspection.
- A token of 129 characters is rejected and remains an `unknown` manual-review item.
- No production behavior changed in this milestone; the existing 1–128 character rule is now covered at both boundaries.

## Validation status
- ZIP archive integrity checked.
- Flutter formatter, analyzer, unit tests, builds, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
