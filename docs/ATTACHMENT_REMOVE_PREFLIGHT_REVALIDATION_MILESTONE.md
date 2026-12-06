# Attachment Remove Preflight Revalidation

## Change

`EncryptedAttachmentService.remove()` validates the receipt path before entering the database transaction. The row could theoretically change between that preflight query/path validation and the transactional delete. Previously, the transaction deleted by attachment ID alone, which could delete a newer row while the subsequent filesystem cleanup still targeted the old preflight path.

The transactional delete now matches all three preflight identity fields:

- attachment ID
- transaction ID
- encrypted relative path

If the row changed or disappeared, the delete count is zero. The method then skips both the audit insert and filesystem cleanup. The existing transaction still makes the row deletion and audit insertion atomic.

## Compatibility

No schema, encryption format, receipt path format, or public API changes. This is a defensive compare-and-delete guard using existing columns.

## Validation

Python tooling tests include source-contract checks for the three-field predicate and the stale-row early return. A Dart source-contract test was added but requires Flutter/Dart to execute. No runtime concurrency test, Flutter analysis, platform build, or device test was performed in this environment.
