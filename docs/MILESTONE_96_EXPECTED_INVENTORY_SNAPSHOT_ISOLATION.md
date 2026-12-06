# Milestone 96: Expected Inventory Snapshot Isolation

`RestoreRollbackReceiptInventoryBuilder.matches` now copies the caller-provided
expected record list into an unmodifiable snapshot before its first `await`.

Why this matters:
- `RestoreReceiptInventory` is immutable only at the field-reference level.
- A caller could previously pass a mutable list and modify it while the
  filesystem inventory was being rebuilt asynchronously.
- Validation could therefore apply to one list state while comparison observed
  a later state.

The comparison now validates and uses only the same immutable list snapshot.
`RestoreReceiptFileRecord` contains final scalar fields, so a list copy is
sufficient for this model.

This closes the mutable expected-list gap within a single `matches` call. It
does not make filesystem traversal atomic or remove path-based TOCTOU risks.
