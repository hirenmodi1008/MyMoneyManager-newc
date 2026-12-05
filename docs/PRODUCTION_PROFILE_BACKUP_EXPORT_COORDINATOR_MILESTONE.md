# Production Profile Backup Export Coordinator Milestone

## Delivered

Added `ProfileBackupExportCoordinator`, which assembles one profile's backup from application-owned sources and returns a password-protected byte stream.

The coordinator collects:

- The closed, encrypted SQLCipher database file through an injected export operation.
- Every regular file under `private_receipts/<profileId>/`.
- The profile's existing encrypted database-key envelope from `ProfileKeyEnvelopeStore`.
- A portable, master-password-wrapped receipt-key envelope from the injected receipt service callback.
- The encrypted registry recovery envelope.
- A versioned profile manifest containing the profile ID and database entry name.

It then encodes the entries with `BackupPayloadArchive` and protects the archive with `PasswordProtectedBackupService`.

## Receipt completeness checks

- The caller supplies database-referenced receipt paths while the profile database is available.
- The coordinator validates that every referenced path belongs to the selected profile and exists among the collected receipt files.
- Missing referenced receipts fail the export rather than silently producing an incomplete backup.
- Empty receipt files and symbolic links in the profile receipt tree are rejected.
- Unreferenced regular files under the profile receipt root are also preserved, rather than silently discarded.

## Lifecycle and integration contract

The reference-listing and portable receipt-key callbacks run before database-file export, because they may depend on the currently open profile database/session. The injected database export operation must close the profile session and enforce the closed-database export rule, such as by calling `SqlCipherProfileDatabaseFactory.exportClosedEncryptedDatabase`.

The caller must supply a master password that has already been verified by the app's credential flow. The coordinator does not verify the master password itself.

The coordinator returns encrypted backup bytes. It does not choose a user-visible destination, invoke a platform file picker, or write to cloud storage. Those are separate UI/platform integration responsibilities.

## Limitations

- This milestone introduces the production assembly coordinator and dependency contracts, but does not wire a user-facing export button or platform save/share sheet.
- Filesystem enumeration rejects observed symbolic links. It is not a complete defense against an attacker racing filesystem changes between enumeration and read; the app-private documents directory remains a trust boundary.
- Native SQLCipher export, secure-storage reads, real receipt-key service integration, and device-specific file handling require Android/iOS integration tests.
- Flutter/Dart SDK was unavailable, so Flutter tests, analyzer, formatter, Android build, and iOS build were not executed.
