# Restore Compensation Crash-Recovery Inspection

## Scope

Adds a read-only inspection API for the two generated names involved in a
staged-file promotion. Android and iOS native handlers use `lstat`, so a
symlink or non-regular filesystem entry is not treated as a valid staged file.
The Dart layer classifies the observed state and always marks it for manual
review.

## Observed states

| State | Meaning | Required handling |
|---|---|---|
| `sourceOnly` | Staged source exists, destination absent | Do not retry automatically; authenticate source against the expected manifest |
| `destinationOnly` | Source absent, destination exists | Do not assume success; authenticate destination against the expected manifest |
| `sourceAndDestination` | Both names exist | Possible interrupted Android hard-link promotion; do not assume same inode or matching contents |
| `neither` | Neither name exists | Treat as missing/ambiguous data; do not recreate or continue automatically |
| `unsafeEntry` | At least one name exists but is not a regular file | Stop and require manual recovery |
| `unavailable` | Native inspection failed or returned no usable result | Fail closed and require manual recovery |

## Platform interruption cases

- Android creates the destination with an exclusive hard link, syncs the
  directory, unlinks the source, and syncs the directory again. A crash can
  leave both names or only the destination. The inspection API deliberately
  does not claim that two names refer to the same inode.
- iOS performs an exclusive same-directory rename. A crash or an error around
  the rename/sync boundary can leave either the source or destination name.
  The inspection API reports the observed names, not a guarantee about durable
  media state.

## Recovery restrictions

Inspection is read-only. It never retries promotion, deletes a name, repairs a
journal, or changes canonical profile files. Every report requires manual
review. Before any later recovery action, the selected file must be
re-authenticated against the transaction's expected profile, generation,
length, and cryptographic digest. Name existence alone is not proof of
correctness. A `destinationOnly` result is not sufficient to mark a restore
transaction complete or permit profile unlock.

## Validation status

Python source-contract suite passed for this milestone. Dart tests, native
compilation, Android/iOS builds, concurrency tests, real interruption tests,
and power-loss durability tests have not run because Flutter/Dart and
platform SDK validation are unavailable in this environment.
