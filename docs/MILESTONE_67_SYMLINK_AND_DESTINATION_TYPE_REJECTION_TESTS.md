# Milestone 67: Symlink and Destination-Type Rejection Tests

## Change

Added focused staging-adapter tests for filesystem entry types at the staging
boundary:

- A symlink source is rejected by the no-follow path type check before any
  staging artifact is created; its target content remains unchanged.
- A directory occupying the requested `.stage` destination is rejected and
  its sentinel file remains unchanged.
- A symlink occupying the requested `.stage` destination is rejected and
  its target file and link remain unchanged.

These tests complement the existing staged-receipt symlink replacement test.
They exercise the adapter's current fail-closed checks without changing
production behavior.

## Safety boundary

The tests prove behavior for the tested filesystem scheduling and platform.
They do not eliminate the time-of-check/time-of-use race between path type
inspection and opening. Dart still lacks portable `O_NOFOLLOW` and
descriptor-relative open semantics. No atomic promotion, portable fsync, or
receipts-directory transaction is implemented.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run because SDK is unavailable.
- Android/iOS builds: not run.
- Native C++ host tests do not exercise these Dart tests.
