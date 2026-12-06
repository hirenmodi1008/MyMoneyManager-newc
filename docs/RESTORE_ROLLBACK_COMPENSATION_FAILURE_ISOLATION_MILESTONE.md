# Restore Rollback Compensation Failure Isolation Milestone

## Problem

The rollback executor previously performed compensation operations sequentially
inside one catch block. If restoring the pre-recovery database failed, the
exception could escape immediately and prevent receipt-directory compensation
from being attempted. The same issue applied to an earlier receipt compensation
failure preventing the remaining preservation attempt.

## Changes

- Each database and receipt compensation is now attempted independently.
- A failed compensation is recorded without skipping subsequent compensation
  attempts.
- If every compensation succeeds, the original operation error is rethrown
  with its original stack trace.
- If one or more compensations fail, a typed exception preserves the original
  error and all compensation errors, with the original stack trace.
- The failure path does not delete the recovery journal, rollback artifacts,
  displaced receipt directory, or saved current database.
- The exception explicitly requires preservation of recovery artifacts and a
  locked profile pending review.
- Added Python and Dart source-contract regression tests.

## Preserved behavior

- Explicit user confirmation and full cryptographic authentication remain
  required before rollback.
- Database and receipt installation order is unchanged.
- Post-rollback SQLCipher, receipt authentication, and table-count verification
  remain required.
- Existing encryption formats, keys, and backup formats are unchanged.

## Safety boundary

This isolates compensation attempts but does not make filesystem operations
atomic or guarantee that compensation succeeds. If any compensation fails,
the profile must remain locked and all remaining artifacts must be preserved
for manual recovery. Runtime filesystem fault-injection tests and Flutter/Dart
execution require a configured Flutter environment.

## Validation

Python source-contract tests validate source structure only. They do not execute
Dart filesystem operations, SQLCipher, or native secure-storage behavior.
