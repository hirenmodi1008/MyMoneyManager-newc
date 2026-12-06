# Milestone 80: Transaction Journal and Crash Reconciliation Coverage

## Scope

This milestone groups regression-contract coverage for the restore transaction
protocol and its read-only crash-recovery reconciler. It adds assertions around
journal decoding, operation history, write-ahead ordering, identity binding,
candidate authentication, native staging ambiguity, and disabled recovery
capabilities. No production Dart behavior was changed.

## Work items completed

### Transaction journal and protocol

1. Assert the 16 KiB encoded journal limit and exact JSON field count.
2. Assert profile identifier, absolute marker path, and lowercase SHA-256 validation.
3. Assert unknown enum values and non-string operation entries are rejected.
4. Assert forward operation history is ordered.
5. Assert rollback operations are ordered and require both live resources to be preserved.
6. Assert in-flight operations match the journal phase and are not already completed.
7. Assert error codes use the bounded uppercase identifier format.
8. Assert rollback/manual-recovery phases require an error code.
9. Assert journal phase matches completed operation history.
10. Assert a completed journal contains a successful verification operation.
11. Assert the runner persists write-ahead intent before the operation and completion only after success.
12. Assert transaction preparation requires fresh, authenticated, profile- and marker-bound authorization.
13. Assert runtime tests retain ordering, simulated interruption, rollback prerequisites, and review-only guards.
14. Assert runtime tests retain journal round-trip and tampered-history rejection.

### Crash-recovery reconciliation

15. Assert expected marker identity is validated before reconciliation.
16. Assert missing journal history returns a blocked report.
17. Assert every journal snapshot is bound to the expected profile and marker.
18. Assert snapshot history can only extend the previous completed-operation prefix.
19. Assert an in-flight operation must be completed consistently or explicitly preserved for manual review.
20. Assert manual-recovery and latest in-flight states force review.
21. Assert only source-only or destination-only native staging observations qualify as unambiguous.
22. Assert candidate reports are unique and identity-bound.
23. Assert both live and preserved-current candidates are required.
24. Assert only fully authenticated candidate reports are returned as choices.
25. Assert report collections are immutable.
26. Assert runtime tests retain identity mismatch, in-flight, staging ambiguity, and authentication rejection scenarios.
27. Assert runtime tests keep execution, unlock, and artifact deletion capabilities disabled.

## Validation limitations

These additions are Python source-contract checks. They validate that important
Dart implementation and runtime-test safeguards remain present, but they do not
execute Dart code. Flutter/Dart tests, analyzer, Android/iOS builds, and device
crash-recovery tests must be run in an environment with the required toolchains.

Validation performed in this environment:

- Focused transaction-protocol source-contract tests: 20/20 passed.
- Focused crash-reconciler source-contract tests: 16/16 passed.
- Full Python tooling suite: 463/463 passed.
- Native C++ host harness: 14/14 checks passed.
- ZIP integrity: passed.
- Flutter and Dart SDKs: unavailable, so Flutter tests and analyzer were not run.
- Android/iOS application builds and device-level crash-recovery tests: not run.

A nonfatal spreadsheet-runtime warmup warning appeared during Python startup;
the test processes exited successfully with all listed tests passing.

The reconciler remains read-only. It does not authorize recovery execution,
profile unlock, or artifact deletion. No claim of production readiness is made.
