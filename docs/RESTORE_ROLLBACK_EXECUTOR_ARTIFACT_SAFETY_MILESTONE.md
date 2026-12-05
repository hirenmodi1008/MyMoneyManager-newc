# Restore Rollback Executor Artifact Safety Milestone

## Production hardening

`RestoreRollbackExecutor.rollback` now revalidates recovery inputs immediately
before the rollback operation:

- staging root and documents directory must be real directories;
- journal and previous-generation database must be regular files;
- previous-generation receipt storage must be a real directory;
- live receipt storage must be absent or a real directory.

All checks use `FileSystemEntity.type(..., followLinks: false)` rather than
`exists()`, which follows symbolic links.

The executor also refuses to proceed if any generated output path for the
preserved current database, displaced receipt directory, or recovery marker
already exists. This prevents accidental overwrites in the extremely unlikely
event of a token collision or stale artifact.

## Regression coverage

Added Dart source-contract tests and Python tooling checks for the no-follow
input checks and output collision guard.

## Validation limits

The checks are best-effort and do not make filesystem type-check plus later
open/rename atomic. Parent-component symlink races remain possible with the
portable Dart filesystem APIs used here. Flutter/Dart execution and device
validation are still required.
