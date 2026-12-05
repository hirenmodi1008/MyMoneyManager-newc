# Receipt Add Payload Cleanup Scope Milestone

## Change

`EncryptedAttachmentService.add()` now keeps the encrypted receipt payload inside one outer `try/finally` scope covering application-documents lookup, directory validation/creation, destination collision checks, file writing, and attachment/audit database writes. The payload is cleared when any of those operations succeeds or fails.

The earlier plaintext and nonce cleanup around encryption remains unchanged. The existing 15 MiB input limit, AES-GCM format, path layout, and database rollback behavior are preserved.

## Validation

Python tooling source-contract tests verify that all post-encryption operations are within the payload cleanup scope and that a database failure still removes the written receipt. These tests do not execute Dart code.
