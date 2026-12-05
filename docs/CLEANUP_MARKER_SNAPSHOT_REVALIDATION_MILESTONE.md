# Cleanup Marker Snapshot Revalidation Milestone

## Changes
- The cleanup executor now re-reads the durable recovery marker immediately before using the original restore journal.
- It verifies marker version, status, profile ID, journal path, preserved-current artifact paths, verified attachment count, and table counts against the previously inspected marker item.
- A changed or malformed marker is rejected and requires a fresh inspection/manual review.
- The already re-read marker map is reused when writing the completion status, avoiding a later unvalidated re-read.

## Safety boundary
- This narrows stale-inspection and marker-substitution risks but does not eliminate filesystem TOCTOU races between validation and later file operations.
- Keep the profile-wide maintenance lock held and all writers stopped throughout the operation.
- The marker is not cryptographically signed. File permissions and authenticated live SQLCipher/receipt checks remain important.
- Cleanup remains non-atomic across multiple files and process crashes.

## Validation status
- ZIP archive integrity checked.
- Flutter formatting, analyzer, unit tests, build, and device tests were not run because the Flutter SDK is unavailable.
