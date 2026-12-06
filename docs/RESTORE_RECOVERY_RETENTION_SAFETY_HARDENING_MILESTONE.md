# Restore Recovery Retention Safety Hardening

## Changes

- Fixed an identifier error in `_recoverPreviousGeneration`: the active profile
  comparison now uses the recovery journal's `item.profileId`. The previous
  source referenced `marker.profileId` where no `marker` variable exists.
- Hardened `RestoreRollbackCryptoAuthenticator` filesystem checks:
  - database must be a regular file;
  - receipt root must be a real directory;
  - every referenced receipt must be a regular file;
  - final-component type checks use `followLinks: false`.
- A fresh screen scan clears session-only preserved-generation authentication
  results so stale verification is not displayed as current.

## Safety limits

The no-follow type checks narrow symlink risks but cannot eliminate a
check-to-open race because the portable Dart file APIs used here do not provide
an atomic no-follow open for all supported platforms. This change does not
delete, rename, or overwrite preserved data.

## Tests added

Source-level tests cover the identifier fix, filesystem type checks, and
clearing stale verification state. Flutter/Dart tests and Android/iOS builds
have not been executed in this environment.
