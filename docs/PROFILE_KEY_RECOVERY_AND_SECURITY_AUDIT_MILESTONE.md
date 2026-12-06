# Profile Key Recovery & Security Audit Milestone

## Delivered

- Added an optional `ProfileKeyEnvelopeInventory` capability, separate from the basic envelope read/write contract.
- Implemented inventory enumeration in `FlutterSecureProfileKeyEnvelopeStore` using the existing `mmm.profile.dbkey.envelope.v1.` key prefix.
- Added `ProfileKeyInventoryAudit`, which compares all registry profiles (active and archived) with stored envelope IDs.
- The audit reports profiles missing wrapped keys and orphaned envelope records that have no matching registry profile.
- Wired the production inventory capability into app composition and added a coordinator test for missing and orphaned records.

## Important behavior and limitations

- The audit reports record presence only. It does not prove that an envelope decrypts successfully or that the underlying SQLCipher database opens. Those checks require master-password verification and database-level verification.
- Orphan records are reported, not automatically deleted. Automatic deletion could permanently destroy recoverable profile data. Master-password rotation is blocked while orphaned envelope records exist, because otherwise those keys could remain wrapped under the old password.
- A custom envelope store that does not implement `ProfileKeyEnvelopeInventory` receives an explicit `UnsupportedError`; the coordinator does not claim a complete audit from partial data.
- The inventory depends on the platform secure-storage plugin's `readAll()` returning the application's stored keys. This must be validated on supported Android and iOS versions.

## Validation status

- Added source-level unit test coverage for missing and orphaned envelope inventory, and for blocking rotation when orphaned records are present.
- ZIP archive integrity is checked when packaging.
- Flutter tests, Dart analysis, Android build, iOS build, and physical-device secure-storage validation require Flutter/Dart SDKs and devices and have not been run in this environment.
