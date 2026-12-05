# Transaction History Sort Index Schema Tests Milestone

## Code changes
- Added schema contract tests for the transaction history composite index.
- Tests check schema version 6, fresh-database index creation, guarded v5-to-v6 migration, and agreement between repository sort order and index columns.
- These are source-contract tests. They do not execute SQLite or prove that a query planner selects the index.

## Validation status
- Reviewed test source against the schema and repository definitions.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
