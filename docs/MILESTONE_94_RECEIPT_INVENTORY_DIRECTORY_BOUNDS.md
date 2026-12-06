# Milestone 94: Receipt Inventory Directory Bounds

The rollback receipt inventory builder now bounds directory traversal as well
as file payload processing.

- At most 10,000 descendant directories by default.
- At most 32 path components below the inventory root.
- Directory-count and path-depth checks reject excess structure before it is
  accepted into the inventory.
- Existing streaming SHA-256 hashing, 64 KiB read chunks, file-count limit,
  per-file size limit, aggregate byte limit, and size-change detection remain.

This bounds common pathological directory-tree shapes, but it does not make
path-based traversal race-free. Descriptor-relative traversal and device-level
validation remain separate requirements.
