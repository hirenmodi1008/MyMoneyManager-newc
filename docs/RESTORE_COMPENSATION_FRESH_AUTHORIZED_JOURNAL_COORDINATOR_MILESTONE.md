# Fresh-Authorized Native Journal Preparation Coordinator

This milestone composes the existing fresh re-authentication gate with native
durable journal preparation.

## Behavior

- The caller supplies the generation comparison previously shown to the user,
  the user's explicit generation choice, and a generated transaction filename.
- Immediately before journal preparation, the coordinator rechecks the marker
  digest and freshly authenticates both generation candidates.
- It requires the fresh authorization to remain bound to the same profile,
  marker, and explicit choice.
- A blocked or mismatched authorization throws before native journal creation.
- Successful preparation creates one exclusive initial journal snapshot and
  reads it back for exact equality.

## Safety boundary

This coordinator only prepares a transaction journal. It does not run
transaction steps, replace canonical database or receipt files, unlock a
profile, or delete recovery artifacts. It does not mark the existing rollback
readiness verifier's journal flag as true. Device-level durability and
Android/iOS build validation remain required.

## Integration status

The orchestration service and contract tests are present. The current recovery
screen still does not construct the generation comparison required by this
coordinator, so the user-facing selection/authentication UI remains a separate
integration task.
