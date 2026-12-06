# Profile Registry New-Device Installation

## Scope

Adds `ProfileRegistrySnapshotInstallationService` to coordinate first-time
installation of one profile's encrypted registry metadata on a clean device.

## Installation order

1. Authenticate and recover the registry encryption key using the offline
   recovery envelope and recovery key.
2. Verify that the encrypted profile snapshot authenticates with the recovered
   registry key and contains exactly the requested profile ID.
3. Import the encrypted snapshot through the store's first-time-only atomic
   import path.
4. Read back the installed registry and verify that it contains exactly the
   requested profile.

## Failure behavior

- A wrong recovery key does not persist a registry key or install a snapshot.
- A profile-ID mismatch prevents snapshot installation.
- Existing registry key, recovery envelope, or registry file are not silently
  overwritten.
- If the recovery key is successfully installed but the profile snapshot then
  fails validation or installation, the recovery envelope and recovered key
  remain so the user can retry the snapshot step. This is intentional and
  avoids deleting a valid recovered key after a later filesystem failure.

## Tests added

- Successful registry key recovery and profile snapshot installation.
- Wrong recovery key leaves the destination without a registry key or registry
  file.
- Profile ID mismatch does not install the registry file.

## Limitations

This installs registry metadata only. It does not install the SQLCipher
profile database, portable database key, receipt key, or receipt files, and it
does not commit a complete profile restore. The current restore UI remains a
read-only verifier. End-to-end restore still requires a separately reviewed
transaction that coordinates all data and key components.

Flutter/Dart tests and Android/iOS builds require the Flutter SDK and have not
been run as part of this source milestone.
