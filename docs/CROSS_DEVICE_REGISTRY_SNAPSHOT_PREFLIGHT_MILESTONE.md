# Cross-Device Registry Snapshot Preflight Milestone

## Scope

This milestone hardens the first-time registry snapshot installation step used
by cross-device profile restore. It does not yet coordinate database-key,
receipt-key, registry, database, and receipt installation as one transaction.

## Changes

- Added a read-only destination check that rejects an existing registry secure
  key or recovery envelope before installation begins.
- Added a read-only check that rejects an existing encrypted profile registry
  file. Existing destination registry data is never overwritten.
- Added `RegistryRecoveryManager.decryptRecoveryEnvelope`, which authenticates
  a supplied recovery envelope in memory without persisting the recovered
  registry key. The caller owns and clears the returned mutable 32-byte key.
- Added `EncryptedFileProfileRegistryStore.verifyProfileEncryptedSnapshotWithKey`
  so the encrypted profile snapshot can be authenticated and checked for the
  exact expected profile ID using the transient recovered key.
- Reordered `ProfileRegistrySnapshotInstallationService`: it now authenticates
  the recovery envelope and profile snapshot before writing the recovery
  envelope, secure registry key, or registry snapshot.
- `recoverWithKey` now clears the decrypted registry-key buffer after secure
  storage takes its copy. Recovery-key bytes are cleared after decryption.
- Added Dart regression coverage for profile mismatch and existing-registry
  destination refusal, plus Python source-contract checks.

## Preserved behavior

- Recovery envelope and encrypted registry snapshot formats are unchanged.
- AES-256-GCM and the existing recovery-key format are unchanged.
- Registry keys remain stored through the existing platform secure-storage
  provider.
- Existing local registry state is never overwritten by this installation
  path.

## Validation

- Python tooling suite: 290/290 PASS.
- ZIP integrity: verified separately in the delivery record.
- Dart/Flutter tests were not run because Flutter and Dart SDKs are unavailable
  in this environment.
- `flutter analyze`, Android/iOS builds, and physical-device tests remain
  pending.

## Remaining limitation

This improves preflight ordering and prevents invalid or mismatched snapshots
from leaving newly persisted registry key material behind. It does not provide
one atomic transaction across registry secure storage, the registry file,
portable database/receipt keys, SQLCipher database installation, and receipt
files. A filesystem failure after successful preflight but during registry
persistence/import may still require explicit recovery before retrying the
larger restore workflow.
