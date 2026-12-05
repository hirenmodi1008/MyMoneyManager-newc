# Pending Marker Conflict Detection Milestone

## Changes
- Pending marker inspection now checks whether the corresponding durable `.json` marker also exists.
- `RecoveryMarkerItem.durableCounterpartExists` exposes this file-presence fact to the recovery UI.
- When both files exist, the explanation explicitly warns that their contents may disagree and both must be preserved for manual review.
- A pending-only marker remains a manual-review condition.
- Added tests for both paired and pending-only cases.

## Safety boundary
- Existence does not establish validity, freshness, or authenticity of either file.
- The reconciler does not compare or merge contents and never chooses a winner automatically.
- Preserve the pending file, durable marker, journal, and recovery artifacts until a reviewed recovery decision is made.

## Validation status
- ZIP archive integrity checked.
- Flutter formatting, analyzer, unit tests, build, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
