# Milestone 84: Fresh Generation Report Validation Coverage

## Scope

This milestone adds regression coverage for malformed or incomplete candidate-authentication reports returned during fresh recovery authorization. Production Dart code is unchanged.

## Added Dart test scenarios

1. Duplicate fresh generation kinds are rejected and produce blocked authorization with no selected generation.
2. An incomplete fresh generation pair is rejected.
3. Candidate reports carrying different compensation-journal digests are rejected.

## Added Python source-contract checks

Three source-contract checks verify that the Dart test file retains each new malformed-report scenario and asserts blocked authorization.

## Safety boundary

The fresh authorization gate remains review-only. No database or receipt generation is installed, no profile is unlocked, and no recovery artifacts are modified.

## Validation

- Focused Python coordinator contract tests: 13/13 passed.
- Full Python tooling suite: 483/483 passed.
- Native C++ host harness: 14/14 passed.
- ZIP integrity: checked after packaging.
- Flutter and Dart SDKs are unavailable in this environment. Dart tests and analyzer were not run.
- Android/iOS builds and physical-device tests were not run.

Python source-contract checks confirm the presence of the Dart test scenarios; they do not compile or execute Dart.
