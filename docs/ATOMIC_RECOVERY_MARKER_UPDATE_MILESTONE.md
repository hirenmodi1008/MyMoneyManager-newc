# Atomic Recovery Marker Update Milestone

## Changes
- Added `AtomicJsonFileWriter` for recovery-marker JSON updates.
- It writes and flushes a sibling `.pending` file before renaming it to the marker path.
- It refuses to overwrite when a pending file already exists, preserving evidence for manual review.
- The verified cleanup executor now uses this writer when recording `cleanup_completed`.
- Added tests for a complete marker write and for preserving the old marker when a pending file already exists.

## Critical platform limitation
- Replacement behavior of `File.rename` when the destination already exists is platform/filesystem dependent. It must be verified on supported Android and iOS versions.
- If replacement rename fails, the old marker and pending file are retained. The app must not automatically delete the pending file or retry without inspection.
- The profile maintenance lock must be held while this write occurs.
- This improves the marker-file update step only. It does not make the multi-file cleanup transaction crash-atomic, and it does not guarantee physical secure erasure.

## Validation status
- ZIP archive integrity checked.
- Flutter formatting, analyzer, tests, build, and device tests were not run because the Flutter SDK is unavailable.
