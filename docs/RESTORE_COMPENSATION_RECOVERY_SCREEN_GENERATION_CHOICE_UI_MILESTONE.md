# Recovery Screen Generation Comparison and Explicit Choice UI

This milestone connects compensation-journal review to the existing recovery
screen.

## User flow

1. The user opens a compensation journal marked for manual review.
2. The user selects and unlocks the matching profile and re-enters the master
   password.
3. The app unwraps the profile database key and receipt key for this operation.
4. The generation authenticator checks the live and preserved-current
   database/receipt pairs.
5. The comparison shows which complete candidates passed authentication and
   informational table-row-count differences.
6. The user must explicitly select one authenticated candidate. No automatic
   preference is applied.
7. The coordinator rechecks the marker digest and freshly authenticates both
   candidates again.
8. Only then does it prepare an exclusive native durable transaction journal
   and read it back for exact snapshot equality.

## Safety boundary

This is review and journal preparation only. It does not run transaction
operations, replace canonical database or receipt files, unlock the profile,
or delete recovery artifacts. It does not mark rollback readiness complete or
issue execution approval.

The current screen uses the active profile's keys, requires the matching
profile to be active, and clears the locally held key buffers in `finally`.
The marker and candidates are checked again before journal preparation.

## Validation

Python source-contract tests cover the UI wiring and fail-closed sequencing.
Dart/Flutter tests, static analysis, Android/iOS builds, and device crash or
power-loss testing remain necessary before production use.
