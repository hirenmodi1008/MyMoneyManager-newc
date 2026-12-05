# Encrypted Profile Registry Snapshot Import

## Scope

This milestone adds a first-time import operation to
`EncryptedFileProfileRegistryStore`. It is intended for a clean installation
after the registry encryption key has already been recovered into secure
storage.

## Import safeguards

- Refuses to import when `profile_registry.mmr` already exists.
- Authenticates and decodes the supplied AES-256-GCM snapshot before writing.
- Writes to a unique temporary file in the registry directory.
- Re-reads and authenticates the staged bytes before atomic rename.
- Removes the temporary file if validation or installation fails.
- Does not store or export plaintext profile metadata.

## Tests added

`test/core/encrypted_profile_registry_snapshot_import_test.dart` covers:
- successful import of active and archived profile metadata;
- rejection of a snapshot encrypted with a different registry key;
- refusal to overwrite an existing registry;
- malformed snapshot rejection without creating a live registry file.

## Important limitations

This is a storage-level import primitive, not an end-to-end restore workflow.
The caller must recover the matching registry encryption key first. The
snapshot represents the complete profile registry, while the current `.mmbak`
backup workflow is scoped to one profile's database and receipts. Importing a
full registry snapshot into a device without the corresponding databases for
all listed profiles could create incomplete profile entries. The current
backup export and restore screens do not call this import method.

Flutter/Dart tests and platform builds must be run in an environment with the
Flutter SDK. Static source checks alone do not establish runtime correctness.
