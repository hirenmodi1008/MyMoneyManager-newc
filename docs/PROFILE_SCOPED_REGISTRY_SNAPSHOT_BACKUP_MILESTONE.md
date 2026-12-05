# Profile-Scoped Encrypted Registry Snapshot in Backup

## Scope

This milestone adds a profile-scoped encrypted registry snapshot to the
existing single-profile `.mmbak` export. It deliberately does not embed the
complete multi-profile registry: a single-profile backup contains only one
profile database and receipts, so restoring metadata for unrelated profiles
could create entries with no corresponding database on the destination.

## Changes

- `EncryptedFileProfileRegistryStore.exportProfileEncryptedSnapshot` exports
  exactly one matching profile record, encrypted with the existing registry
  AES-256-GCM key and registry AAD.
- `verifyProfileEncryptedSnapshot` authenticates the encrypted snapshot using
  an already persisted registry key and confirms its sole profile ID. It does
  not create a key.
- `ProfileBackupExportCoordinator` now requires and archives the snapshot at
  `registry/profile.snapshot`.
- The profile backup export screen supplies the encrypted profile metadata.
- The read-only backup verification screen requires and authenticates this
  entry before reporting successful verification.
- Tests cover single-profile scope, ciphertext not exposing profile names,
  expected-profile mismatch, missing profile rejection, and archive inclusion.

## Important limitations

- The snapshot is still encrypted with the source device's registry key. A
  destination device must first recover that key from
  `recovery/registry-recovery.envelope` before the snapshot can be verified or
  imported.
- The current restore screen verifies backups against an already open local
  profile and the local registry key. It does not install the recovery key,
  import the snapshot, create a profile, or commit a restore on a new device.
- This is profile metadata packaging and read-only verification, not a complete
  cross-device restore workflow.

## Validation

The new and updated Dart tests are included but require Flutter/Dart SDK to run.
Static source checks and archive integrity checks do not replace those tests or
Android/iOS builds.
