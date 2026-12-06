# Milestone 79: Restore Filesystem Contract Hardening

## Scope

This milestone groups related regression-contract improvements around
`FileCompensationTransactionJournalStore` and `VerifiedFileStagingAdapter`.
It strengthens the Python tooling suite's ability to detect drift between the
Dart implementation and its runtime regression tests. No production Dart
behavior was changed in this milestone.

## Work items completed

1. Assert safe generated transaction journal filename validation.
2. Assert journal storage requires an existing real directory.
3. Assert exclusive journal locking and guaranteed unlock/close cleanup.
4. Assert exclusive journal creation and buffered flush.
5. Assert transaction identity cannot change across appended snapshots.
6. Assert the journal reader enforces its 1 MiB and 256-record limits.
7. Assert invalid UTF-8 and partial final journal records are rejected.
8. Assert journal snapshot identity and monotonic operation progress.
9. Assert staged receipt paths are absolute, normalized, and generated-name validated.
10. Assert staged receipt metadata uses a lowercase SHA-256 digest and nonnegative length.
11. Assert the in-memory snapshot ceiling remains fixed at 16 MiB.
12. Assert staging metadata is rejected before opening or creating artifacts.
13. Assert staging uses exclusive destination creation and preserves failed-copy evidence.
14. Assert the same byte stream is hashed and copied.
15. Assert verified handles are rewound and ownership is retained only on success.
16. Assert bounded snapshots are immutable and enforce both receipt and caller limits.
17. Assert runtime tests retain journal append ordering and partial-tail rejection coverage.
18. Assert runtime tests retain staging input and destination rejection cases.
19. Assert runtime tests retain receipt revalidation, empty-file, and tamper coverage.

## Validation status

The Python tests are source-contract checks. They do not execute Dart code and
do not replace Flutter runtime tests. Flutter/Dart tests, analyzer, Android/iOS
builds, and device-level filesystem testing must be run in an environment with
the relevant SDKs and toolchains installed.

Validation performed in this environment:

- Focused Python contract tests: 25/25 passed.
- Full Python tooling suite: 438/438 passed.
- Native C++ host tests: 14/14 passed.
- ZIP integrity: passed.
- Flutter/Dart SDK: unavailable, so Dart tests and analyzer were not run.
- Android/iOS application builds: not run.

The restore receipts-directory transaction executor remains disabled. This
milestone does not claim race-free filesystem operations or production
readiness.
