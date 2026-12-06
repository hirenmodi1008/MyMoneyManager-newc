# Milestone 32: Selected Receipts Archive Extraction Staging

## Scope
- Adds a bounded extractor for the authenticated `MMMRCPT1` archive.
- Rechecks the archive fingerprint against the Milestone 31 preparation.
- Extracts only into a newly created, isolated child directory under the private native staging root.
- Creates files exclusively, rejects duplicate paths, absolute paths, traversal, backslashes, symlinks, special entries, truncated payloads, and trailing bytes.
- Rebuilds the extracted receipt manifest and checks file count and total bytes against the prepared inventory.
- Rechecks the source archive fingerprint after extraction.

## Safety boundary
- The extracted tree is staging evidence only. It is not the canonical profile receipt directory.
- No canonical files are replaced, no journal is appended, and no database is installed.
- No rollback, unlock, or artifact cleanup is exposed.
- Portable Dart filesystem APIs do not provide directory fsync. Files are flushed, but power-loss durability of the extracted tree is not claimed. Native directory-sync support is a separate requirement before any installation step.

## Validation
- Source-contract checks and ZIP integrity checks are performed during packaging.
- Dart/Flutter tests, analyzer, formatter, Android/iOS builds, native device tests, and power-loss tests remain unverified unless run in the required SDK/device environment.
