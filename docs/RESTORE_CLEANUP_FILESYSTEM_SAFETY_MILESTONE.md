# Restore Cleanup Filesystem Safety Milestone

## Changes
- Cleanup now refuses to proceed if either expected previous-generation rollback artifact is missing.
- Before deletion, it checks filesystem object types without following links.
- The database rollback artifact must be a regular file.
- The receipt rollback artifact must be a real directory.
- Symlinks and special filesystem objects are rejected instead of being deleted as if they were ordinary recovery artifacts.
- Existing explicit confirmation, fresh live-profile authentication, profile binding, and path checks remain prerequisites.

## Safety boundary
- These checks reduce accidental deletion and link-substitution risks, but they do not eliminate all filesystem race conditions.
- The app must keep the profile locked and stop every database/receipt writer for the entire cleanup operation.
- Multi-file cleanup is still not crash-atomic. If interrupted, preserve remaining artifacts and require manual review.
- Flash-storage deletion is not guaranteed to securely erase historical physical copies.

## Validation status
- Source change included in the ZIP.
- ZIP archive integrity checked.
- Flutter format, analyzer, unit tests, build, and device tests were not run because the Flutter SDK is unavailable.
