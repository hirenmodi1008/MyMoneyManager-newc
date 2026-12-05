# Portable Database Key Envelope Milestone

## Purpose

The earlier database-key envelope was bound to the destination installation's master-credential salt. Copying that device-local envelope to another installation could not be decrypted even when the user supplied the same master password.

## Changes

- Added a portable AES-256-GCM database-key envelope with an independent 32-byte PBKDF2 salt stored in the envelope.
- Uses PBKDF2-HMAC-SHA256 with 310,000 iterations and HKDF context separation: `MyMoneyManager/portable-profile-db-key-wrap/v1`.
- Authenticates version, profile ID, KDF, iteration count, salt, nonce, ciphertext, and MAC structure. Profile ID is also bound as AES-GCM associated data.
- Backup export now writes this portable envelope instead of copying the device-local envelope.
- Read-only backup verification opens the portable envelope using the supplied, locally verified master password.
- The destination's local database-key envelope and secure storage are not changed by verification.
- Added tests for portability across independently salted local master-credential records, wrong-password rejection, and profile-substitution rejection.

## Safety boundary

This milestone enables portable database-key authentication and staged SQLCipher verification. It does not create a profile on a fresh installation, import the registry recovery envelope, commit the database/receipt files, or install a new device-local key envelope. Those steps require a separate transactional integration with profile registry creation and rollback.

## Verification

Dart/Flutter tests and platform builds must be run in an environment with the Flutter SDK. Static source inspection and archive integrity checks alone do not prove native SQLCipher or secure-storage behavior.
