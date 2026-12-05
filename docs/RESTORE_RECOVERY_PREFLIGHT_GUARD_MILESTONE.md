# Restore Recovery Preflight Guard

## Scope

Adds a read-only preflight guard before backup verification and again before
the destructive restore commit.

## Behavior

- Inspects restore journals using the existing `BackupRestoreCrashRecovery`.
- Allows a new restore only when the staging root contains no pending restore
  journal.
- Blocks both valid-but-unresolved journals and invalid journals.
- Does not delete, rewrite, promote, or otherwise mutate recovery artifacts.
- Rechecks immediately before commit to reduce the chance that a recovery
  journal appeared after the backup was first verified.

## Tests added

- No pending journal permits the workflow.
- A journal requiring manual recovery blocks it.
- An invalid journal also blocks it.

## Boundaries

This guard does not perform recovery. It deliberately preserves all artifacts
and requires the separate recovery review/decision workflow to resolve them.
It does not claim that the existing recovery workflow is fully integrated into
this screen. Flutter/Dart tests and Android/iOS builds have not been run here.
