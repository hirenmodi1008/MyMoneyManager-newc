# Preserved Generation Retention Inventory

## Scope

Adds read-only retention metadata to recovery-marker inspection and the
recovery screen.

## Behavior

- Exposes the cleanup executor's already-persisted `cleanup_completed_utc`
  value as a parsed UTC `DateTime`.
- Displays the exact UTC completion timestamp and elapsed time since cleanup.
- Shows whether preserved database and receipt paths were recorded in the
  completed marker.
- A future-dated timestamp is explicitly identified for manual review.

## Policy boundary

No retention duration is assumed. The project has not yet defined a user-
approved retention period, backup redundancy requirement, or cross-writer
maintenance-lock guarantee sufficient for destructive deletion. Therefore
this milestone does not add a delete action and does not change recovery files.

The displayed elapsed duration is informational, not proof that a preserved
copy is valid or a recommendation that it is safe to delete. Cryptographic
authentication remains a separate action.

## Tests added

Source tests cover UTC timestamp exposure, UI age display, and the absence of
an invented expiry threshold or preserved-generation deletion action.

Flutter/Dart tests and Android/iOS builds have not been run in this environment.
