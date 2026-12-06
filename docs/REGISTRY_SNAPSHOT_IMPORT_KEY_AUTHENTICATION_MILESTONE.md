# Registry Snapshot Import Key Authentication and Write Serialization

## Scope

This milestone hardens `EncryptedFileProfileRegistryStore.importEncryptedSnapshot`.

## Safeguards

- Import requires a `WritableRegistryEncryptionKeyProvider` with an already
  persisted registry key. It checks `hasStoredKey()` before calling
  `getOrCreateKey()`.
- If no key has been recovered, import fails without generating a new key.
- Import is placed on the same serialized write queue as `writeAll`, preventing
  a concurrent registry write from racing the first-time install.
- Existing destination registry files remain protected from overwrite.
- Snapshot authentication and staged-file re-authentication remain required
  before the temporary file is atomically renamed into place.

## Tests added

The snapshot import test now verifies that an absent key is not generated and
that import is rejected before any registry file is created. Existing import
coverage includes success, wrong-key rejection, overwrite protection, and
malformed input.

## Limitations

This remains a storage-level import primitive. It does not connect the import
operation to the `.mmbak` restore UI or restore the databases for every profile
listed in a complete registry snapshot. Flutter/Dart tests and Android/iOS
builds require the Flutter SDK and have not been run in this environment.
