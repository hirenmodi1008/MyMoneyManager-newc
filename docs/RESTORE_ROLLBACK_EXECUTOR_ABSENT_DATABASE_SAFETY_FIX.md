# Restore Rollback Executor: Prior Database Absence Safety

## Finding

During previous-generation recovery, the live database may be absent because
an interrupted restore had already replaced or removed it. If rollback
installation then failed after the previous database was installed, the
executor's failure handler restored a saved current database only when one
existed. In the prior-absence case it could leave the newly installed database
in place while receipt rollback was reversed.

## Change

The failure handler now restores the pre-recovery database state in both cases:
- If a current database had been saved, restore that saved encrypted database.
- If no current database existed before recovery, delete the newly installed
  database when the recovery attempt fails after installing it.

This keeps the database state aligned with the receipt-directory rollback
path as far as the executor's best-effort recovery logic can guarantee.

## Validation

Source-level regression checks were added for both branches. Flutter/Dart
tests and platform builds have not been run because the SDK is unavailable.
