# Profile Restore Execution: Session Shutdown Gate

## Scope

Adds `ProfileRestoreExecutionCoordinator`, a tested execution boundary between
read-only backup verification and the existing database/receipt commit
coordinator.

## Safety behavior

- Rechecks that the verification report belongs to the target profile.
- Requires 32-byte database and receipt keys.
- Requires every reported attachment to have been verified.
- Closes all active profile database sessions before commit.
- Checks that no open profile handles remain after shutdown.
- Refuses to call the commit coordinator if shutdown fails or any handle remains.
- Uses transient key copies and clears those copies in `finally`.

## Tests added

- Session close happens before commit.
- Failed session close blocks commit.
- Remaining open handle blocks commit.
- Wrong-profile or incomplete verification report is rejected before shutdown.

## Boundaries

This is not yet the complete user-facing restore flow. The caller must still
authenticate and install the profile registry snapshot and secure-storage
database/receipt key envelopes before invoking the execution step. The
existing commit coordinator replaces only the encrypted database and receipt
directory, with its own rollback journal and live cryptographic verification.

Flutter/Dart tests and platform builds require the Flutter SDK and have not
been run in this environment.
