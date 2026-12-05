# Milestone 83: Fresh Authorization Failure-Path Coverage

## Scope

This milestone extends regression coverage for the fresh authorization coordinator's failure paths. Production Dart behavior is unchanged.

## Added Dart test scenarios

1. A marker digest read exception aborts the coordinator before candidate authentication is called.
2. An exception from the candidate authentication callback aborts journal preparation.
3. A choice that was not authenticated in the reviewed comparison is rejected before either callback runs.

These tests complement existing coverage for changed markers, unauthenticated selections, explicit-choice preservation, and rejection of fallback to a different authenticated generation.

## Added Python source-contract checks

Three source-contract checks verify that the Dart test file retains the new failure-path cases and their expected callback invocation counts.

## Safety boundary

The coordinator remains review-only. No selected generation is installed, no profile is unlocked, and no recovery artifact is deleted or replaced.

## Validation

- Focused Python coordinator contract tests: 10/10 passed.
- Full Python tooling suite: 480/480 passed.
- Native C++ host harness: 14/14 passed.
- ZIP integrity: checked after packaging.
- Flutter and Dart SDKs are unavailable in this environment. Dart tests and analyzer were not run.
- Android/iOS builds and physical-device tests were not run.

Python source-contract checks inspect that the Dart scenarios remain present. They do not compile or execute the Dart tests.
