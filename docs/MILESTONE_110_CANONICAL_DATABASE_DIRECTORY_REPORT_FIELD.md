# Milestone 110: Canonical Database Directory in Integrity Report

## Change

The selected-generation final integrity digest already included the canonical database parent directory path in schema v2. The public read-only `SelectedGenerationFinalIntegrityReport` now exposes that same resolved value through `canonicalDatabaseDirectoryPath`.

The verifier populates the report field directly from `canonical.databaseDirectoryPath`, matching the value used by the staging isolation check and evidence digest. This closes an observability gap: callers inspecting the report can now see the canonical database parent path that the verifier evaluated, rather than seeing only the database file path and receipt directory path.

## Safety

This is report-surface visibility only. It does not add filesystem race protection, authorize installation, or enable replacement, rollback, unlocking, or deletion. All report capability getters remain false.

## Validation

- Focused source-contract tests: 4/4 passed.
- Full Python tooling suite: 549/549 passed.
- Native C++ host tests: 14/14 passed.
- Flutter/Dart tests, analyzer, Android/iOS builds, and physical-device tests: not run unless explicitly reported otherwise.
