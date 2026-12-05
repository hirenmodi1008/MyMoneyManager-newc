# Master Password Rotation & Profile Key Rewrapping Milestone

## Implemented

- Added `MasterPasswordRotationService` to verify the current master password, create a fresh PBKDF2-HMAC-SHA256 credential verifier record, and re-wrap each supplied profile's existing 32-byte SQLCipher key.
- Preserves the existing profile envelope format (version 1), AES-256-GCM, profile-bound associated data, and HKDF context. The database encryption keys themselves are not changed.
- Generates a fresh 32-byte credential salt and fresh 12-byte AES-GCM nonce for each re-wrapped profile envelope.
- Writes a durable rotation journal before changing any profile envelope. The new credential verifier is written only after all new envelopes have been written.
- Added recovery logic: if the stored credential is still the old record, restore old envelopes; if it is the new record, finish writing new envelopes. If neither record matches, recovery fails closed and callers must block profile unlock.
- Added an OS-secure-storage-backed journal adapter using `flutter_secure_storage`.
- Added tests for successful multi-profile rewrapping, incorrect current password, duplicate profile IDs, pending-journal blocking, and incomplete profile inventory rejection.

## Required integration contract

- The caller must provide the complete set of profile IDs that have wrapped database keys. The base `ProfileKeyEnvelopeStore` remains non-enumerable; the production Flutter secure-storage implementation additionally supports the optional `ProfileKeyEnvelopeInventory` capability for auditing stored envelope IDs.
- `recoverPendingRotation()` must run before any profile unlock or database open.
- The UI/session layer must block profile unlock if journal recovery throws.
- This service is not yet wired into the master-credential screen or app-wide session flow.
- The journal is a single secure-storage value containing old/new credential verifier records and old/new encrypted envelopes. Confirm platform secure-storage item-size limits against the maximum supported profile count before production rollout.

## Recovery model

The journal is persisted before envelope mutation. The credential verifier record is the commit discriminator:
- Current verifier equals the old verifier: roll back to all old envelopes.
- Current verifier equals the new verifier: roll forward to all new envelopes.
- Neither matches: stop and fail closed.

This assumes each individual secure-storage write is atomic and durable. The journal does not provide a multi-key transaction at the operating-system storage layer.

## Verification status

- Source and test files are included.
- ZIP integrity is checked separately.
- Flutter tests, formatter, analyzer, Android build, and iOS build were not run because Flutter/Dart SDK is unavailable in this environment.
