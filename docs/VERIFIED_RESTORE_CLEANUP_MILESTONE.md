# Verified Restore Cleanup Milestone

## Added
- Explicit cleanup executor requires user confirmation.
- Re-reads and validates the original restore journal and constrains rollback paths to expected profile-specific locations.
- Authenticates the live SQLCipher database and all referenced receipts using the supplied keys.
- Compares live attachment count and table counts against the rollback completion marker.
- Deletes only the superseded previous-generation database, previous receipt rollback directory and original restore journal.
- Updates the recovery marker to `cleanup_completed`.
- Intentionally retains the pre-rollback/current-generation database and receipt copies for a separate retention decision.

## Required caller contract
- Keep the profile locked and stop all writers during cleanup.
- Supply the actual live SQLCipher database path from the database factory.
- Run marker inspection immediately before cleanup.
- Obtain explicit confirmation and keys through the established authentication flow.
- After cleanup, re-run marker inspection and normal profile authentication before unlocking.

## Important limitations
- This is not a crash-atomic multi-file deletion. If interrupted mid-cleanup, the marker remains in its prior state and missing artifacts cause manual-review status. Do not retry blindly; re-inspect first.
- The preserved current-generation copies are deliberately not deleted.
- The cleanup timestamp is operational metadata, not a cryptographic signature.
- Build, analyzer, unit tests and device tests were not run because Flutter SDK is unavailable.
