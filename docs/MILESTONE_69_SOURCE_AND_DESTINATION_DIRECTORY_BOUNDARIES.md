# Milestone 69: Source and Destination Directory Boundary Tests

## Change

Added filesystem boundary tests for the staging adapter's source and
destination directory preconditions:

- A directory supplied as the source is rejected before a `.stage` file is
  created.
- A symlink supplied as the destination directory is rejected by the
  no-follow directory type check; no staging artifact appears in its target.
- A missing destination directory is rejected and is not implicitly created.

These tests verify the existing contract that the source must be a regular
file and the destination must already exist as a real directory. Production
behavior was not changed.

## Safety boundary

The tests do not remove the time-of-check/time-of-use race between filesystem
type inspection and open. Dart still lacks portable `O_NOFOLLOW` and
descriptor-relative open semantics. No atomic promotion, portable file and
parent-directory fsync, or receipts-directory transaction is implemented.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run because SDK is unavailable.
- Android/iOS builds: not run.
- Native C++ host tests do not exercise these Dart tests.
