# Restore Commit Finalization Failure Isolation Milestone

## Problem

The restore commit coordinator previously kept rollback handling active while
it deleted rollback artifacts after the newly installed database and receipt
generation had already passed live cryptographic authentication. If one
cleanup deletion succeeded and a later deletion failed, the catch block could
attempt rollback after part of the rollback material had already been removed.

## Changes

- Added a durable `live_generation_authenticated` journal phase after live
  database and receipt authentication succeeds and before rollback-artifact
  cleanup begins.
- Added an explicit in-process commit boundary. Errors after this boundary
  no longer enter the rollback path.
- Kept the journal and any remaining artifacts when finalization cleanup
  fails, so startup inspection can identify the interrupted cleanup.
- Updated read-only crash-recovery inspection to recognize the new phase and
  explain that the live generation was authenticated before cleanup stopped.
- The recovery inspector continues to require explicit review and does not
  delete artifacts or automatically roll back this phase.
- Added Python and Dart source-contract regression tests.

## Preserved behavior

- Database and receipt installation order is unchanged.
- SQLCipher, receipt encryption, key formats, and backup formats are unchanged.
- Live cryptographic authentication and table/attachment count comparisons
  remain required before the authenticated commit phase is written.
- Failures before live authentication continue to use the existing rollback
  path.

## Safety boundary

This milestone isolates post-authentication cleanup failures. It does not
make the database and receipt-directory swap physically atomic, prove
power-loss durability, or automate cleanup recovery. If finalization cleanup
fails, the journal and remaining artifacts must be reviewed explicitly before
another restore is attempted. Flutter/Dart tests, `flutter analyze`, native
builds, and device tests require a configured Flutter environment.

## Validation

Python source-contract tests validate the ordering and recovery recognition
in source. They do not execute Dart filesystem operations, SQLCipher, or
native secure-storage behavior.
