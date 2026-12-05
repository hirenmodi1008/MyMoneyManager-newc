# Restore Cleanup Marker Validation Milestone

## Changes
- Tightened read-only recovery-marker reconciliation for `cleanup_completed`.
- A completed marker must record all three deletion flags as `true`.
- The original restore journal must also be absent; a mismatch is classified as an invalid marker requiring manual review.
- Added focused tests for a valid completion record, an incomplete deletion record, a still-present journal, and the separate awaiting-cleanup state.

## Safety boundary
- This is consistency validation, not cryptographic proof that deleted files cannot be recovered.
- It does not retry cleanup, delete files, authenticate the live SQLCipher database, or unlock a profile.
- If cleanup was interrupted before the completion marker was written, the existing manual-review path remains in force. Do not retry blindly.

## Validation status
- Source and test files were added to the project.
- Flutter formatting, analyzer, unit tests, and device tests were not run because the Flutter SDK is unavailable in this environment.
