# Restore Journal Safe Inspection Milestone

## Production hardening

Hardened `BackupRestoreCrashRecovery.inspect` and journal parsing:

- Journal-shaped symbolic links and special filesystem entries are now
  surfaced as invalid recovery items rather than silently skipped.
- Journal inspection checks the final path component without following links.
- Journal reads are capped at 64 KiB before JSON decoding.
- UTF-8 decoding is strict; malformed byte sequences are rejected.

The read-only recovery flow does not attempt to repair, replace, or delete any
journal or associated artifact.

## Regression coverage

Added Dart tests for a journal symlink, an oversized journal, invalid UTF-8,
and a directory whose name matches the journal naming convention. Existing
valid-journal discovery tests remain.

## Validation limits

The Python tooling suite checks source contracts and test registration. It
does not execute the Dart filesystem tests. Symlink behavior may vary by host
and target filesystem. Flutter SDK execution and Android/iOS validation remain
necessary before release.
