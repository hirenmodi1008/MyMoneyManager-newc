# Cross-Device Registry Recovery Installation Milestone

## Scope

This milestone adds a guarded first-time installation path for the encrypted
profile-registry recovery envelope on a new device. It does not restore the
profile registry file or complete the profile backup restore.

## Changes

- Added `hasStoredKey()` to the writable registry-key provider contract so the
  app can check secure storage without accidentally creating a random key.
- Implemented the check in `FlutterSecureRegistryKeyProvider` using a
  read-only secure-storage lookup.
- Added `RegistryRecoveryManager.installAndRecoverOnNewDevice`.
- The method refuses to run if a registry key or recovery envelope already
  exists on the destination.
- It imports the structurally validated encrypted envelope, authenticates it
  using the supplied offline recovery key, and stores the recovered 256-bit
  registry key only after AES-GCM authentication.
- If authentication fails, the newly imported recovery-envelope file is
  deleted. Existing destination material is never overwritten.
- Added tests for successful new-device recovery, wrong-key cleanup, and
  existing-key/envelope overwrite protection.

## Important limitation

The backup currently carries the encrypted registry recovery envelope, not a
copy of the encrypted profile-registry data file itself. This milestone
installs the registry encryption key only. A separate registry snapshot or
reconstruction step is still required to restore profile names, metadata, and
archive state. It also does not coordinate database and receipt installation.

## Verification

The tests are added but have not been executed unless Flutter/Dart tooling is
available. Source-level checks and ZIP integrity are reported in the delivery
message.
