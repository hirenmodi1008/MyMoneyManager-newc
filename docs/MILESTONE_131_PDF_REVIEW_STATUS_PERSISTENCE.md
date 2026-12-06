# Milestone 131: PDF review status persistence

## Included
- Review and exclusion decisions are persisted in platform secure storage.
- Each saved record is keyed by the SHA-256 fingerprint of the selected PDF bytes, not its filename.
- Reopening the same unchanged PDF restores its reviewed/excluded line numbers.
- A changed PDF produces a different fingerprint and starts with a separate review record.
- Reviewed and excluded states remain mutually exclusive.
- Read-after-write verification is performed before the UI updates its visible decision state.
- Stored data contains only versioned line-number decisions. PDF bytes and extracted text are not persisted by this feature.

## Privacy and limitations
- Review records remain local to this device's secure storage. They are not synced to Google Drive.
- The record is not guaranteed to survive app data removal, secure-storage reset, or device migration.
- The UI still does not create, modify, or delete transactions.
- Hashing requires reading the selected PDF bytes into memory. The 20 MB file-size limit is checked before reading and rechecked after reading.
- Exact TrackWallet PDF layout remains unverified until a genuine export sample is tested.

## Validation
Source-contract tests cover hash-keyed storage, decision validation, secure-storage persistence, restoration, and the no-import boundary. Flutter/Dart SDK availability is checked separately; this milestone must not be described as Flutter-built or device-tested unless those checks are run in an environment with the SDK.
