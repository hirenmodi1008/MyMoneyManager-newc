# Backup Payload Assembly Milestone

## Delivered

- Added a deterministic, versioned binary payload archive.
- Supports assembling named byte entries such as a SQLCipher database file,
  encrypted receipt files, receipt-key envelopes, registry recovery envelope,
  and profile metadata. The caller supplies the bytes.
- Manifest records entry names and byte lengths.
- Decoder validates magic/version, manifest schema and size, entry count,
  duplicate names, entry lengths, and trailing bytes.
- Entry names reject absolute paths, backslashes, drive-like colon paths,
  empty segments, `.` and `..`, reducing path traversal risk during restore.
- Added tests for round trip, path traversal, malformed/truncated input,
  unsupported versions, trailing bytes, and empty inputs.

## Integration boundary

This milestone does not read the profile database or receipt directory itself.
The application orchestration layer must:
1. close the active profile session and obtain the SQLCipher file export;
2. collect encrypted receipt files and key/recovery envelopes;
3. include only files belonging to the selected profile;
4. encode the entries with this archive;
5. encrypt the entire archive with `EncryptedBackupContainer`;
6. write the encrypted container to a user-selected destination.

During restore, authenticate/decrypt the outer container first, decode the
archive, stage files under an app-private directory, validate all profile
identifiers and keys, and only then commit using a rollback-capable process.

## Limitations

- The archive is in-memory and not streaming. Large receipt collections can
  require substantial memory.
- It has no compression, file hashes, or per-entry authentication; integrity
  comes from the outer AES-GCM container once integrated.
- It is not yet a user-facing backup/restore workflow.
- No Flutter SDK was available, so analyzer, build, and tests were not run.
