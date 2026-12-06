# Restore Recovery Marker Reconciliation Milestone

## Added
- Startup scanner for `restore_recovery_<profileId>_<token>.json` markers.
- Validates marker version, status, profile ID, filename, journal path and preserved-current artifact paths.
- Checks whether the original restore journal and preserved current-generation artifacts still exist.
- Exposes verified attachment and table-count metadata recorded by the rollback executor.
- Distinguishes verified rollback awaiting cleanup, invalid marker and changed/missing artifacts.
- Inspection is read-only.

## Important security boundary
A marker is a local status record, not a cryptographic proof. Its stored counts must not replace fresh verification. Before profile unlock or cleanup, the caller must authenticate the currently live SQLCipher database and every referenced receipt using the correct keys. Invalid or changed artifacts must be preserved for manual review.

## Not included
- No automatic journal deletion or artifact cleanup.
- No cryptographic signature/MAC for the marker.
- No profile unlock decision or UI.
- No build, analyzer, unit tests or device tests because Flutter SDK is unavailable.
