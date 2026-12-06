# Encrypted Profile Registry Snapshot Export Milestone

## Scope

This milestone adds an authenticated export primitive for the encrypted
profile registry file. It is a foundation for app-level cross-device
migration, not yet a complete registry restore or backup integration.

## Changes

- Added `EncryptedFileProfileRegistryStore.exportEncryptedSnapshot()`.
- The method first calls `readAll()`, forcing the existing AES-256-GCM
  registry snapshot to authenticate and decode before ciphertext bytes are
  returned.
- It exports the existing encrypted registry file without converting profile
  metadata to plaintext.
- The snapshot contains all profiles, including archived profiles, because
  the registry is app-wide rather than profile-local.
- An uninitialized or tampered registry cannot be exported.

## Regression tests added

- Exported ciphertext restores all active and archived profile metadata when
  placed on a second installation using the same recovered registry key.
- Export refuses a tampered encrypted registry.
- Export refuses an uninitialized registry.

## Important limitation

This method does not yet add the registry snapshot to `.mmbak`, install it on a
new device, or coordinate registry replacement with database/receipt restore.
The snapshot contains all profile metadata and therefore must only be included
inside the authenticated, password-protected backup. A later milestone must
integrate export and safe first-time import as one coordinated workflow.

## Verification

Tests are added but have not been executed unless Flutter/Dart tooling is
available. Source-level checks and ZIP integrity are reported separately.
