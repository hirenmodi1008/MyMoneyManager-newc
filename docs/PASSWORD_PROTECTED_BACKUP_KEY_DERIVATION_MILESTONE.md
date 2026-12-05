# Password-Protected Backup Key Derivation Milestone

## Scope

This milestone adds a password-based backup wrapper around the existing AES-256-GCM encrypted backup container. It does not change SQLCipher database-key management, the master-password verifier, profile-key envelopes, or the offline registry recovery key.

## Implementation

- Added `PasswordProtectedBackupService`.
- Derives a 256-bit backup key using PBKDF2-HMAC-SHA256 with 310,000 iterations and a fresh 128-bit random salt for each backup.
- Uses the derived key only in memory and clears the mutable key and password-byte buffers after use.
- Keeps the existing inner AES-256-GCM container, which authenticates the profile ID and ciphertext before returning plaintext.
- Encodes a versioned outer header containing the KDF work factor and salt.
- Rejects unsupported versions and work factors before running the KDF, preventing untrusted backup metadata from selecting an excessive iteration count.
- Requires a 12-character minimum backup passphrase. The user must retain this passphrase; there is no password reset for a standalone backup file.

## Tests added

- Password-protected backup round-trip.
- Wrong password rejection.
- Cross-profile restore rejection.
- Modified KDF salt rejection.
- Unsupported KDF work-factor rejection.
- Short passphrase rejection.

## Security and compatibility notes

- This uses PBKDF2-HMAC-SHA256, not Argon2id. The current project dependencies do not include an Argon2 implementation, so no Argon2id claim is made.
- This is a new backup-file wrapper format (`MMPB`, version 1). Existing `MMBK` backups remain readable through `EncryptedBackupContainer`; this service does not silently reinterpret or migrate them.
- This feature does not implement password rotation, recovery of a forgotten backup passphrase, cloud backup, or scheduled backup.

## Verification status

- Source and tests are included in the milestone ZIP.
- ZIP integrity is checked independently.
- Flutter tests, formatter, analyzer, Android build, and iOS build were not executed because the Flutter/Dart SDK is unavailable in this environment.
