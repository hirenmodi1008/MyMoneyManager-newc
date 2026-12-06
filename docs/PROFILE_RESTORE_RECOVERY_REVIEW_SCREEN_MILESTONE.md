# Profile Restore Recovery Review Screen

## Scope

Adds a user-facing, read-only recovery review screen and navigation from the
Profiles screen.

## What it displays

- Pending restore journal profile ID, status, interrupted phase, and the
  inspection explanation.
- A preflight assessment for keeping the current generation.
- A preflight assessment for restoring the previous generation.
- Whether each choice is currently blocked by missing or inconsistent
  artifacts, or ready for the next explicit verification stage.

## Safety boundary

This screen is intentionally inspection-only. It does not authenticate the
rollback generation with SQLCipher and receipt keys, does not call the rollback
executor, and does not mutate or delete recovery artifacts. "Preflight ready"
means only that the planner found the required paths/artifacts; it is not proof
that the data is cryptographically valid. The preflight guard continues to
block new backup restore while any journal remains.

Invalid journals are shown as blocked and should be escalated for careful
manual review. Do not delete their files.

## Tests added

- Source-level checks that the screen uses the journal inspector and decision
  planner but does not invoke the rollback executor.
- Navigation check from Profiles.

Flutter/Dart tests and Android/iOS builds have not been run in this environment.
