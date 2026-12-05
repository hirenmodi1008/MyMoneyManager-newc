# Milestone 85: Generation Comparison Input Validation Coverage

## Scope

This milestone adds regression coverage for invalid comparison inputs accepted by neither generation decision nor recovery authorization. Production Dart code is unchanged.

## Added Dart test scenarios

1. A generation report containing a negative table row count is rejected with `ArgumentError`.
2. Two reports with an empty compensation-journal digest are rejected with `ArgumentError`.

The tests exercise the existing planner validation rules directly. They complement prior coverage for duplicate and incomplete report sets, profile mismatch, and inconsistent journal digests.

## Added Python source-contract checks

Two checks verify that the Dart planner test file retains the negative-count and empty-digest rejection scenarios.

## Safety boundary

The generation planner remains read-only. It does not select a winner automatically, execute recovery, unlock a profile, or mutate recovery artifacts.

## Validation

- Focused Python planner contract tests: 7/7 passed.
- Full Python tooling suite: 485/485 passed.
- Native C++ host harness: 14/14 passed.
- ZIP integrity: checked after packaging.
- Flutter and Dart SDKs are unavailable in this environment. Dart tests and analyzer were not run.
- Android/iOS builds and physical-device tests were not run.

Python source-contract checks confirm that the Dart regression cases remain in the project. They do not compile or execute Dart.
