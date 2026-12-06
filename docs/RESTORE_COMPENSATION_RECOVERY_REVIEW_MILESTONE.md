# Restore Compensation Recovery Review Milestone

## Purpose

A durable compensation-intent journal is a signal that rollback compensation may
have been interrupted. Its presence alone cannot establish which database and
receipt generation is live or valid.

## Changes

- Added `RestoreCompensationRecoveryReviewPlanner`, a read-only review planner
  for entries already classified as `compensationNeedsManualReview`.
- Revalidates the compensation journal as a regular file without following
  symbolic links and reads at most 64 KiB plus one byte.
- Revalidates the journal schema, profile identity, operation allowlist, and
  original restore-journal path confinement.
- Reports whether the original restore journal, live database, and live receipt
  directory are present, missing, or unsafe/unknown.
- Returns the planned compensation operation names as immutable data.
- The review result explicitly cannot mutate files or authorize profile unlock.
- Requires fresh SQLCipher and receipt cryptographic authentication before a
  human recovery decision.
- Added Dart runtime test coverage and Python source-contract checks.

## Safety boundary

This milestone does not execute compensation, inspect or trust preserved
artifact paths from the intent journal, authenticate database or receipt
ciphertext, delete artifacts, or decide which generation should win.
Filesystem presence is not integrity verification. A profile remains locked
until a separately authorized recovery flow verifies the selected generation.

## Validation limits

Python tests validate source contracts and do not execute Dart code or native
filesystem/SQLCipher behavior. Dart/Flutter tests, `flutter analyze`, Android
and iOS builds, and device testing require the Flutter SDK and platform
toolchains.
