# Cross-Device Receipt Key Installation Milestone

## Scope

This milestone makes the existing portable receipt-key import usable before a
restored database has been opened. It does not perform a complete profile
restore or replace database/receipt files.

## Changes

- Added a small `ReceiptKeyStorage` abstraction for the profile receipt key.
- Added `FlutterSecureReceiptKeyStorage`, backed by
  `FlutterSecureStorage`, as the production implementation.
- `EncryptedAttachmentService.database` is optional only for key-envelope
  installation. Database and receipt-file operations still require a matching
  `ProfileDatabaseHandle`; `_guard` rejects a missing or mismatched handle.
- Portable receipt-key import authenticates profile-bound AES-GCM envelope
  contents with the verified master password, then writes the 32-byte key to
  the profile-specific secure-storage key.
- Import refuses to overwrite an existing receipt key.
- The decrypted key buffer is cleared even when secure-storage writing fails.
- Added standalone tests using an in-memory storage adapter for installation
  without an open database, overwrite refusal, wrong-password rejection, and
  profile-substitution rejection.

## Security boundary

The import operation only writes a key to platform secure storage. It does not
prove that the destination profile registry exists, import the registry
recovery envelope, install the SQLCipher database, or commit receipt files.
The profile identifier must come from an authenticated backup manifest, and
full restore must coordinate all these operations with rollback protection.

## Verification

Tests are added but have not been executed unless Flutter/Dart tooling is
available. Source-level checks and ZIP integrity are reported in the delivery
message.
