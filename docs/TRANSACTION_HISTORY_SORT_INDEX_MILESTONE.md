# Transaction History Sort Index Milestone

## Code changes
- Added a composite SQLite index for the transaction history's existing sort order: `occurred_at DESC, created_at DESC`.
- Added the same index to fresh profile database creation.
- Increased the finance schema version from 5 to 6 and added a guarded v5-to-v6 migration using `IF NOT EXISTS`.
- The repository query already orders by `occurred_at DESC, created_at DESC`; this change adds an index aligned with that ordering without changing the visible sort behavior or transaction data.

## Validation status
- Reviewed the schema version bump, fresh-install index creation, and upgrade migration path.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
