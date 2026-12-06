# Transaction History Deterministic Sorting Milestone

## Code changes
- Added `id DESC` as a final tie-breaker to transaction history ordering.
- Transactions with identical `occurred_at` and `created_at` values now have a deterministic order.
- Replaced the two-column history index with a three-column index matching the full ordering: `occurred_at DESC, created_at DESC, id DESC`.
- Increased schema version from 6 to 7.
- Added a v6-to-v7 migration that drops the superseded index and creates the new index.
- Updated schema contract tests to expect schema version 7 and the full deterministic ordering.

## Validation status
- Reviewed the repository order clause, fresh schema index, and migration path for matching columns.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
