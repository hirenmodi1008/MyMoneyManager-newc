# Milestone 93: Receipt Inventory Resource Bounds

The rollback receipt inventory builder previously loaded every file into memory
with `readAsBytes()` before hashing it. The builder now hashes files through a
64 KiB file-handle read loop and enforces configurable safety limits:

- Maximum 10,000 files per inventory.
- Maximum 15 MiB plus the AES-GCM nonce/tag overhead per file.
- Maximum 2 GiB total inventory bytes.
- Rejects invalid resource-limit configuration, non-regular filesystem entries,
  symbolic links, and file size changes observed while reading.

The inventory remains deterministic: records are sorted by relative path and
retain the same SHA-256 digest representation. These checks bound memory use and
inventory work; they do not eliminate path-based TOCTOU races or provide an
atomic filesystem snapshot.

Flutter/Dart behavior tests are included but require the Flutter/Dart SDK to
execute. Python source-contract and native host validation are reported in the
milestone handoff.
