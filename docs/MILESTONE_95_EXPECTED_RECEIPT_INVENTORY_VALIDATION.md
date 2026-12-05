# Milestone 95: Expected Receipt Inventory Validation

`RestoreRollbackReceiptInventoryBuilder.matches` now validates the supplied
expected inventory before walking the receipt directory.

The expected metadata must:
- Have a file count matching the records list and within configured limits.
- Have a nonnegative aggregate byte count within configured limits.
- Contain only relative safe paths within the configured depth.
- Contain per-file lengths within configured bounds.
- Use canonical 64-character lowercase hexadecimal SHA-256 fingerprints.
- Be strictly sorted by relative path, which also rejects duplicate paths.
- Have a sum of record lengths equal to the declared aggregate byte count.

Malformed expected metadata returns `false` without starting filesystem
inventory work. Valid metadata continues through the existing inventory
rebuild and exact comparison.

These checks validate the inventory structure; SHA-256 remains an integrity
fingerprint, not authentication. Receipt AES-GCM authentication remains
required, and path-based traversal is not claimed to be TOCTOU-safe.
