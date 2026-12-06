# Milestone 177: Bank SMS failed-attempt history

## Delivered

- Bank SMS import history now includes both successful and failed attempts.
- A failed transaction batch is first rolled back by the existing atomic `createMany` operation. The screen then attempts to write a separate, profile-scoped failure audit event.
- Failure history stores only aggregate counts (detected, selected, duplicate, invalid) and the generic code `atomic_batch_save_failed`.
- Failure history deliberately excludes raw SMS bodies, amount, merchant, reference, account suffix, and exception text.
- The history list labels successful and failed attempts separately. Failed entries explicitly show that no transactions were saved.
- If recording the failure history itself fails, the original import failure remains the user-visible outcome. No claim is made that the failed-attempt entry is guaranteed in that case.
- Gujarati and Hindi labels were updated for the combined recent-attempts history.

## Safety and transaction semantics

Successful transaction rows and their success audit row remain in one database transaction. Failed transaction rows roll back first; only then is the metadata-only failed-attempt row written in a separate transaction. This avoids a false success record and does not weaken the all-or-nothing import guarantee.

## Verification

- Python tooling suite: 860 tests passed.
- Added source-contract checks for failure recording, metadata minimization, and combined history query.
- Added SQLite simulation showing transaction rollback followed by a separate metadata-only failure audit insert.
- Flutter/Dart SDK was not available in this environment; Dart formatting, analyzer, Flutter tests, Android/iOS builds, and device testing were not run.
