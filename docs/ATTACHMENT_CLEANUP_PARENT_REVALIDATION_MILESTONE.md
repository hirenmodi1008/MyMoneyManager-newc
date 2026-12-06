# Attachment Cleanup Parent Revalidation Milestone

## Change

`EncryptedAttachmentService._bestEffortDeleteReceiptFile` now reacquires the application documents directory and resolves the candidate using the existing canonical, profile-scoped receipt path validator immediately before deletion.

The resolver rechecks each parent directory with `followLinks: false`. The cleanup helper then confirms the resolved path matches the requested file and deletes only a regular, non-link leaf. Cleanup remains best-effort and does not replace the original write or database error.

## Scope and limitations

- Receipt layout and encryption format are unchanged.
- No-follow checks reduce the risk of deleting through a replaced parent symlink, but Dart's path-based check-then-delete sequence is not an atomic `openat`/`unlinkat` operation. A filesystem race remains possible between validation and deletion.
- This is source-contract validation, not a runtime filesystem race test.
