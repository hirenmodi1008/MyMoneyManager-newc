# Milestone 68: Staging Input Validation Tests

## Change

Added a focused test that verifies invalid staging metadata is rejected before
the adapter begins filesystem staging work.

Covered invalid inputs:
- a traversal-style generated staging filename;
- a SHA-256 string containing uppercase characters;
- a malformed, too-short SHA-256 string; and
- a negative expected source length.

The test asserts that each call throws `ArgumentError`, no `.stage` artifact
is created, and the source file remains unchanged.

This protects the adapter's preflight contract and complements the existing
filesystem-entry and integrity-failure tests. No production behavior was
changed in this milestone.

## Safety boundary

These checks validate caller-supplied metadata only. They do not eliminate
filesystem path-check/open races, provide portable `O_NOFOLLOW`, or implement
atomic promotion, portable file and parent-directory fsync, or a
receipts-directory transaction.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run because SDK is unavailable.
- Android/iOS builds: not run.
- Native C++ host tests do not exercise this Dart test.
