# Profile Restore Marker Reconciliation and Safe Cleanup UI

## Scope

Extends the recovery review screen to inspect durable recovery markers and
expose the existing verified cleanup executor through a deliberate user flow.

## Marker reconciliation

- Scans durable recovery markers independently of interrupted commit journals.
- Displays marker status, profile ID, verified receipt count, and the
  reconciler's artifact-consistency explanation.
- Only `verifiedRollbackAwaitingCleanup` markers expose the cleanup action.
- `cleanupCompleted` markers are shown as completed.
- Invalid, pending, or changed-artifact markers remain blocked for manual review.

## Cleanup sequence

1. Reinspect the selected marker and require it to remain eligible.
2. Verify the master password.
3. Unwrap the profile database key and read the receipt key.
4. Authenticate the live restored SQLCipher database and all referenced
   encrypted receipts, and compare counts with the rollback marker.
5. Ask for a separate destructive confirmation.
6. Close all profile sessions and verify the database factory has no open
   handles.
7. Run cleanup through `ProfileMaintenanceCoordinator` and its per-profile
   OS-backed maintenance lock.
8. The cleanup executor re-reads the marker and journal, validates artifact
   paths and types, re-authenticates the live generation, deletes only the
   superseded previous database, previous receipt directory, and original
   restore journal, then records cleanup completion.
9. Reopen the profile and rescan markers.

## Retention boundary

The preserved pre-rollback/current-generation database and displaced receipt
directory are deliberately NOT deleted by this cleanup action. They remain
available for a separate retention and deletion decision.

## Failure handling

If cleanup fails part-way through deletion or marker update, the marker may
show changed artifacts or invalid state. Do not retry blindly or delete
remaining files manually. The UI attempts to reopen the live profile if it
closed the session before a cleanup failure, and reports separately if reopen
also fails. Cancelling the destructive confirmation returns the screen to its
non-loading state.

The executor uses an in-process serialization gate and the UI uses a
profile maintenance lock, but full cross-isolate writer coordination still
depends on all writers cooperating with the same lock.

## Validation

Static source checks and ZIP integrity are performed. Flutter/Dart tests and
Android/iOS builds have not been run in this environment.
