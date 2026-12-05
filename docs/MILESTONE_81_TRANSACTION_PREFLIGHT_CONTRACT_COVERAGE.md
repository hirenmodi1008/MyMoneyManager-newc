# Milestone 81: Transaction Preflight Contract Coverage

## Scope

Expanded the Python source-contract suite for
`RestoreCompensationTransactionPreflight`. This preflight is read-only and
checks that the initial durable journal and both authenticated generations
remain suitable for a preservation transaction. No production Dart code was
changed.

## Coverage added

1. Preparation report identity and candidate count validation.
2. Presence of both live and preserved-current candidate kinds.
3. Marker regular-file validation and digest recheck.
4. Exactly one initial prepared journal snapshot, with no completed or
   in-flight operation.
5. Native staging directory non-overlap with all four generation artifact
   paths.
6. Database and receipt root type checks, including empty database rejection.
7. Receipt tree limits of 10,000 files and 2 GiB.
8. Deterministic receipt manifest ordering and path/length/content-digest input.
9. Re-fingerprinting both generations after the first complete scans.
10. Runtime test coverage for successful read-only preflight, explicit-choice
    mismatch, and failed authentication.
11. Runtime test assertions that candidate database bytes remain unchanged.

## Validation

The added checks are source-contract tests. They confirm that the safeguards
remain represented in the Dart implementation and its runtime test suite, but
they do not execute Dart code.

Flutter/Dart tests and analyzer require an installed Flutter/Dart SDK.
Android/iOS builds and device-level filesystem tests remain separate
verification requirements. No restore mutation, rollback, profile unlock, or
artifact cleanup capability was enabled.

## Results recorded for this archive

- Focused transaction-preflight source-contract tests: 17/17 passed.
- Full Python tooling suite: 474/474 passed.
- Native C++ host harness: 14/14 checks passed.
- ZIP integrity: verified.
- Flutter and Dart SDKs were not available in this environment, so Dart tests
  and analyzer were not run.
- Android/iOS builds and physical-device tests were not run.

A nonfatal spreadsheet-runtime warmup warning occurred during Python startup;
the test commands exited successfully and reported all tests passing.
