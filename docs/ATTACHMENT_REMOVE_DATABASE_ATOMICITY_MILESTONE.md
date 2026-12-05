# Attachment Remove Database Atomicity Milestone

## Change

`EncryptedAttachmentService.remove()` now deletes the attachment row and inserts its audit event inside one database transaction. The audit event uses the same UTC timestamp captured for the operation. If the audit insert fails, the database transaction can roll back the attachment-row deletion and the receipt file is not deleted.

After the transaction commits, receipt-file deletion is attempted with the existing no-follow, best-effort cleanup helper. If filesystem cleanup fails, an inaccessible orphan encrypted file may remain; the database row and audit event remain consistent. This avoids a dangling attachment row but does not provide cross-resource atomicity between SQLite and the filesystem.

## Validation

Python tests verify the source contract only. Dart source-contract tests were added but require Flutter/Dart tooling to execute. No Flutter SDK, `flutter analyze`, Dart test run, APK build, or device test is claimed by this milestone.
