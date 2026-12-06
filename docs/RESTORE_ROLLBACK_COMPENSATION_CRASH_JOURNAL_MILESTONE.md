# Restore Rollback Compensation Crash Journal Milestone

## Problem

Compensation attempts were isolated from one another, but a process crash
between compensation operations could leave no durable indication that
rollback compensation had started and might be incomplete.

## Changes

- The rollback executor writes an exclusive, flushed compensation-intent JSON
  journal before starting the first compensation operation.
- The journal records the profile identity, original restore journal path,
  preserved-current artifact paths, and the bounded list of planned operations.
- The journal is removed only after every compensation operation succeeds.
- If compensation fails, or the process stops before journal retirement, the
  journal remains as a recovery signal.
- Startup recovery-marker inspection recognizes these journals using bounded
  reads, no-follow file-type checks, safe profile/token validation, and
  staging-root validation for the original journal path.
- The reconciler reports the journal as requiring manual recovery review. It
  does not execute compensation, trust the artifact paths, delete files, or
  authorize profile unlock.
- Added Python and Dart source-contract regression tests.

## Preserved behavior

- Existing rollback authentication and explicit confirmation requirements are
  unchanged.
- Database and receipt compensation operations remain independently attempted.
- Existing backup, database, receipt, and encryption formats are unchanged.

## Safety boundary

This is a durable intent journal, not an automatic crash-recovery executor.
A remaining journal means one or more compensation operations may or may not
have completed. The profile must remain locked until the live database and
receipts are independently authenticated and a recovery decision is explicitly
made. A crash after all compensations succeed but before journal deletion is
conservatively reported for manual review.

## Validation

Python source-contract tests validate source structure only. They do not
execute Dart filesystem operations, SQLCipher, or native secure storage.
Flutter/Dart tests and platform builds require the corresponding SDKs.
