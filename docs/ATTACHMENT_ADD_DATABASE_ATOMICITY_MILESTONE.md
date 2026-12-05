# Attachment Add Database Atomicity Milestone

## Change

`EncryptedAttachmentService.add()` now inserts the `transaction_attachments` row and its corresponding `audit_events` row inside one `ProfileDatabaseHandle.transaction`. Both rows use the same UTC creation timestamp.

If either insert fails, the database transaction rolls back both writes. The existing best-effort receipt-file cleanup then removes the encrypted file created for the failed operation, while preserving the original database error.

## Scope and limitations

This change addresses the partial-database-write case where the attachment row could previously remain after the audit insert failed and the receipt file was deleted. Filesystem and database operations are not one atomic transaction; a process crash between writing the file and committing the database transaction can still leave an orphan file. Existing filesystem cleanup remains best-effort.

No receipt encryption format, key derivation, AAD, or file-size limit was changed.

## Validation

A Python source-contract regression test covers transactional grouping, shared timestamp usage, and failure cleanup. These checks do not execute Dart code or simulate a real SQLCipher transaction. Flutter/Dart analysis, tests, builds, and device validation remain required.
