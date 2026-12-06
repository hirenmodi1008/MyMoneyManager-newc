# Milestone 202: Restore execution security regression coverage

## Goal

Continue the complete My Money Manager project without weakening financial-data
safety. This milestone concentrates on the destructive restore boundary, where
an incorrectly handled database key, open SQLCipher session, or stale recovery
artifact could compromise a profile.

## Changes

- Added `profile_restore_execution_key_zeroization_test.dart` with focused
  regression cases for transient database/receipt key buffers.
- The tests retain references to the exact transient buffers passed to the
  committer and verify that the coordinator overwrites them after a successful
  commit and after a commit exception.
- Added a failure-path case proving that transient buffers are still cleared
  when closing database sessions fails before the committer is invoked.
- Added source-contract tests for the production restore screen composition:
  session shutdown, restore committer adapter, and commit coordinator wiring.
- Added source-contract tests that the recovery UI re-inspects recovery state
  before rollback, requires explicit confirmation, and reopens the profile only
  after the rollback executor returns.
- Added a guard test that native durable-journal preparation does not silently
  flip rollback readiness or the execution approval gate.

## Safety boundary retained

The ordinary verified backup restore flow remains wired through
`ProfileRestoreExecutionCoordinator` and `BackupRestoreCommitCoordinator`.
The separate advanced compensation transaction still does **not** receive
execution approval: `journalDurablyPersisted` remains false in the live rollback
readiness verifier. Native journal creation/read-back is preparation evidence,
not proof that the complete transaction lifecycle is crash-safe.

No automatic recovery, financial data repair, transaction mutation, account
balance change, ledger mutation, or profile unlock behavior was added.

## Validation

- Python tooling suite: **1,023 passed**.
- Added Dart test file: `test/core/backup/profile_restore_execution_key_zeroization_test.dart`.
- Dart/Flutter test execution and formatting were not run because neither
  `dart` nor `flutter` is available on PATH in this environment.
- Android/iOS builds and device crash/power-loss testing remain outstanding.
- Existing Python tooling suite emitted ResourceWarnings for unclosed SQLite
  connections in `test_financial_integrity_audit.py`; the suite still exited
  successfully. This pre-existing warning is recorded rather than hidden.

## Next release gates

1. Run Dart formatter, analyzer, and all Flutter tests on the pinned Flutter
   toolchain.
2. Build Android and iOS targets and execute restore/recovery scenarios on
   real devices, including interrupted operations and power loss.
3. Integrate the native durable compensation journal into the full transaction
   executor only after its lifecycle and rollback behavior can be validated.
4. Validate TrackWallet import against real exports and continue cross-module
   financial integrity testing.
