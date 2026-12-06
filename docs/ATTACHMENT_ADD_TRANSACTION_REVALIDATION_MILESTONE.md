# Attachment Add Transaction Revalidation Milestone

## Change

`EncryptedAttachmentService.add()` originally checked that the target money transaction was active before reading and encrypting the selected receipt. The receipt operation can take time, so the transaction could be soft-deleted after that initial check but before the attachment and audit rows were inserted.

The add operation now rechecks `money_transactions` from inside the same database transaction that inserts `transaction_attachments` and `audit_events`. The query requires both the requested transaction ID and `is_deleted = 0`.

If the transaction is no longer active, the operation throws before either database insert. The existing transaction rollback and best-effort receipt-file cleanup path then run.

## Compatibility

- No database schema or migration changes.
- No receipt encryption, key, nonce, AAD, or file-format changes.
- No changes to attachment or audit record formats.
- Existing initial active-transaction check remains as an early rejection; the in-transaction check is the authoritative revalidation before writes.

## Validation

- Python tooling source-contract suite: 274 tests passed.
- Added Dart source-contract tests for the in-transaction active-state recheck.
- Updated an existing Dart source-contract test to match the current cleanup helper implementation (`validated.path` / `validated.delete()`).
- ZIP integrity checked after packaging.

Flutter/Dart tests, `flutter analyze`, Android/iOS builds, and device tests were not run because the Flutter/Dart SDK and platform build toolchains are unavailable in this environment. The source-contract tests do not replace runtime database concurrency tests.
