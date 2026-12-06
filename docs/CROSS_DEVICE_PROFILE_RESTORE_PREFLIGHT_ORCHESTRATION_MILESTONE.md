# Cross-Device Profile Restore Preflight Orchestration Milestone

## Purpose

Coordinate read-only authentication of the portable registry snapshot, SQLCipher
database-key envelope, and receipt-key envelope before destination key material
is installed.

## Changes

- Extracted `ProfileRegistrySnapshotInstallationService.verifyOnNewDevice` as
  an explicit read-only verification operation. The existing install operation
  now calls this verification before persisting the registry recovery key or
  importing the registry snapshot.
- Added `EncryptedAttachmentService.decryptPortableKeyEnvelope`, which
  authenticates a portable receipt-key envelope without writing secure storage.
  It returns an independent mutable key buffer owned by the caller.
- Refactored receipt-key import to use the read-only decrypt method and clear
  the returned key buffer after secure-storage persistence.
- Added `CrossDeviceProfileRestorePreflightService` to verify the registry
  recovery envelope and profile-scoped snapshot, reject pre-existing local
  database/receipt keys, authenticate both portable key envelopes, and clear
  both transient key buffers in `finally` blocks.
- Added source-contract regression coverage in Python tooling and Dart tests.

## Preserved behavior

- Portable receipt-key envelope version, JSON fields, PBKDF2-HMAC-SHA256
  iteration count (310,000), HKDF context, AES-GCM AAD, nonce, ciphertext, and
  authentication-tag formats are unchanged.
- Portable database-key envelope format and cryptographic parameters are
  unchanged.
- Registry recovery and snapshot formats are unchanged.
- Existing destination keys are never overwritten by preflight.

## Security boundary and limitations

- This milestone is read-only preflight orchestration. It does not install the
  database key, receipt key, registry key, SQLCipher database, or receipt files.
- It is not an atomic restore transaction. A later commit coordinator still
  needs explicit compensation/rollback capabilities for secure-storage writes,
  registry files, database files, and receipt files.
- Callers must serialize preflight with the later install operation and must
  keep the profile locked until the complete database and receipt restore has
  been verified. Preflight alone does not prevent a concurrent state change
  between verification and installation.
- Cryptography-library/runtime internal copies cannot be guaranteed to be
  zeroized by application-level buffer cleanup.

## Validation

Python source-contract tests can validate the intended source structure. Dart
source-contract tests are added but require Flutter/Dart tooling to execute.
Flutter analysis, Android/iOS builds, SQLCipher integration, secure-storage
integration, and physical-device tests must be run in a configured environment.
