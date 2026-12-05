# Milestone 97: Expected Inventory Path Topology Validation

The expected rollback receipt inventory validator now rejects impossible
file-tree topology. A path recorded as a file cannot also be an ancestor
directory of another recorded file.

For example, the same expected inventory cannot contain both `folder` as a
file and `folder/receipt` as another file. Such a structure cannot exist in a
normal filesystem tree and should not be accepted as canonical expected state.

The check is performed while validating the already-snapshotted, sorted record
list, before filesystem traversal begins. Existing digest, path safety, depth,
size, ordering, uniqueness, and aggregate metadata checks remain.

This validates metadata topology only. It does not establish a race-free
filesystem snapshot or replace receipt AES-GCM authentication.
