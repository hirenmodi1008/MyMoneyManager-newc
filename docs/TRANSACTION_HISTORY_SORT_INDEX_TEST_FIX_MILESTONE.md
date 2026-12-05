# Transaction History Sort Index Test Alignment Milestone

## Code changes
- Corrected the schema contract test to expect schema version 7 rather than the previous version 6.
- Updated the migration test description to accurately refer to the v6-to-v7 migration.
- Added an assertion that the earlier v5-to-v6 migration block remains present, protecting the upgrade path for databases that skip directly to a newer app version.
- Kept the checks for the v7 stable index, removal of the superseded index, and repository/index ordering agreement.

## Validation status
- Ran text-level consistency checks in this environment: schema version 7, fresh stable index, v7 migration, and repository order all matched.
- Reviewed the updated test source.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
