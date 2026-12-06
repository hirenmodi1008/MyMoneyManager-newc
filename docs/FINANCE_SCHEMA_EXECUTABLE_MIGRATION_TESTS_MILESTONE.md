# Finance Schema Executable Migration Tests Milestone

## Code changes
- Replaced several source-text-only migration assertions with tests that call `FinanceSchema.migrate` using a recording database fake.
- Added an upgrade-path test from schema v5 to v7, checking the v6 index creation and v7 replacement sequence.
- Added a v6-to-v7 test checking that only the old-index drop and stable-index creation statements are emitted.
- Added a current-v7 test confirming no migration SQL is emitted when opening a database already at the current version.
- Kept checks that repository ordering matches the three-column stable index.

## Validation status
- Reviewed fake database method signature against the `dynamic` database calls in `FinanceSchema.migrate`.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment. These tests are added but have not been executed.
