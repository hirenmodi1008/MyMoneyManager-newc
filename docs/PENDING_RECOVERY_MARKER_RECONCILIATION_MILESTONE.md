# Pending Recovery Marker Reconciliation Milestone

## Changes
- Recovery-marker inspection now detects sibling `.json.pending` files produced by the staged marker writer.
- Pending files are surfaced as `pendingMarkerNeedsManualReview`.
- The reconciler does not parse, promote, overwrite, or delete a pending marker automatically.
- Added tests that verify a pending marker is surfaced and retained, while unrelated pending files are ignored.

## Recovery rule
A pending marker may represent an interrupted completion-state update. It is not sufficient proof that cleanup completed. Preserve it, the durable marker, and any related recovery artifacts. Require a manual recovery decision after inspecting the journal and authenticating the live profile.

## Validation status
- ZIP archive integrity checked.
- Flutter formatting, analyzer, unit tests, build, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
