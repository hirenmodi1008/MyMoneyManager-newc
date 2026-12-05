# Recovery interruption and envelope validation milestone

## Changes

- A newly generated recovery secret is temporarily persisted using platform secure storage before the recovery envelope is committed.
- If the app closes before the user confirms offline storage, the recovery screen reloads the same pending key rather than creating a replacement or permanently losing access to the secret.
- The pending secret is cleared only after the acknowledgement has been written successfully.
- The pending secret is not written to preferences, application logs, or the recovery envelope.
- Recovery-envelope structural validation checks the exact 65-byte format, magic header, and supported version. This replaces a recursive self-call that prevented validation from completing.
- Added a manager test for resuming pending setup and clearing the pending value after acknowledgement.

## Security and behavior notes

- The pending key is temporarily available to the app through platform-protected secure storage until acknowledgement. This is an intentional interruption-recovery tradeoff. It is not a permanent backup of the user's offline key.
- The user must still write the key to a safe offline location and explicitly confirm this before the pending copy is deleted.
- This milestone does not implement full app backup, cross-device envelope transfer UI, biometric gating, or complete key rotation/revocation.
- A valid envelope structure does not prove authenticity. AES-GCM authentication is checked only when the recovery key is used to decrypt it.

## Verification status

- Source-level changes and ZIP archive integrity are checked.
- Flutter/Dart SDK is not available in this environment, so `dart format`, `flutter analyze`, and Flutter tests have not been run. Do not treat this milestone as build-verified.
