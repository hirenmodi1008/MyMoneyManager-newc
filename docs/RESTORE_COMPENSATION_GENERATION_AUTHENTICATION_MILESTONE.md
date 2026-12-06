# Restore Compensation Generation Cryptographic Authentication Milestone

## Purpose

A compensation intent journal may describe a partially completed rollback.
Filesystem presence alone cannot establish that the live and preserved files
form valid generations.

## Changes

- Added `RestoreCompensationGenerationAuthenticator`.
- Revalidates the compensation journal as a regular file and reads at most
  64 KiB plus one byte.
- Validates profile identity, journal status, operation allowlist, and the
  original restore-journal path.
- Constrains preserved database and receipt paths to the exact generated
  profile-scoped locations for the journal token.
- Authenticates the live database/receipt pair independently using the
  existing SQLCipher and AES-GCM rollback authenticator.
- Authenticates the preserved-current database/receipt pair independently
  when both paths were recorded and both artifacts are safe regular filesystem
  objects.
- Reports missing or incomplete pairs as unavailable rather than treating
  file presence as authentication.
- Returns immutable results with database table counts and receipt counts.
- Added Dart runtime tests with a controlled authenticator double and Python
  source-contract regression tests.

## Safety boundary

This milestone does not choose a winning generation, execute compensation,
rename or delete artifacts, write recovery markers, or unlock a profile.
Authentication success for one pair does not imply that another pair is valid
or that it should replace the live generation. Recovery remains a separate,
explicitly confirmed operation. Caller-owned key buffers remain caller-owned
and must be cleared by the caller.

## Validation limits

Python tooling tests validate source contracts only. Dart runtime tests,
`flutter analyze`, Android/iOS builds, and physical-device verification require
the Flutter/Dart SDK and platform toolchains.
