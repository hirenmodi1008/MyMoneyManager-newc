# Milestone 135: Indexed PDF review history loading

## Included
- Adds a dedicated secure-storage index containing only the SHA-256 fingerprints of saved PDF review records.
- On subsequent history opens, reads the index and then reads each referenced record individually. It no longer calls `readAll()` on the normal indexed listing path.
- Existing installations without an index are migrated once by scanning the existing secure-storage keys for this feature's namespace.
- The index is validated for schema version, fingerprint format, and duplicate fingerprints.
- Missing records referenced by the index are treated as stale entries and removed from the index after a successful scan.
- Saving a new review record updates and verifies the index before writing the review payload.
- Deleting a record removes the payload, verifies deletion, then updates the index. A stale index entry is cleaned during the next listing if index update fails.

## Data and privacy
- The index stores fingerprints only. It does not store PDF names, contents, extracted text, amounts, or transaction data.
- The index and review decisions remain in platform secure storage and are device-local.
- Existing per-PDF review record format remains version 1 and is backward compatible.
- First open after upgrading may perform one full secure-storage scan to discover existing review records. Later history opens use indexed reads.

## Performance scope
- This reduces key-discovery overhead after the one-time migration. It does not provide database-grade paging: the current secure-storage API still requires reading each indexed record to compute counts and timestamps, and the UI still filters/sorts the loaded result set before showing 25 rows per page.
- Flutter/Dart SDK is unavailable in this environment. Source-contract tests are used here; Flutter analyzer, APK build, and on-device performance tests remain pending.
