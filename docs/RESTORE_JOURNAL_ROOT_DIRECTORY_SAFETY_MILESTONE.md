# Restore Journal Root Directory Safety Milestone

## Production hardening

`BackupRestoreCrashRecovery.inspect` now validates both its staging root and
documents directory using filesystem type checks with link following disabled.

- A missing staging root still means there are no journals to inspect.
- A staging root that is a symlink or regular file is rejected.
- A documents directory that is missing, a symlink, or a non-directory is
  rejected rather than used to derive profile receipt paths.
- Discovered recovery items are sorted by journal path for deterministic
  presentation across filesystems.

These checks inspect the final directory component. They do not provide an
atomic no-follow guarantee for every parent component or eliminate all
filesystem time-of-check/time-of-use races.

## Regression coverage

Added Dart tests for a linked staging root, file staging root, linked
documents directory, and stable ordering of multiple journals.

## Validation limits

Python tooling tests verify source contracts and Dart test presence, not
execution of Dart filesystem operations. Flutter SDK and Android/iOS runtime
validation remain necessary before release.
