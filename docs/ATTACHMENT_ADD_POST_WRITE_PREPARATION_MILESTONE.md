# Attachment Add Post-Write Preparation Milestone

## Change

`EncryptedAttachmentService.add()` previously generated the attachment ID and creation timestamp after writing the encrypted receipt file. If secure random ID generation failed at that point, execution could leave the newly written file behind because it had not yet entered the database transaction cleanup handler.

The attachment ID and timestamp are now prepared before `destination.writeAsBytes()`. Once the file write succeeds, execution proceeds directly into the existing database transaction handler, which removes the file if the attachment/audit transaction fails. Partial write cleanup remains unchanged.

## Compatibility

No database schema, receipt path, encryption format, AES-GCM parameters, or stored data format changed.

## Validation

Four Python source-contract tests and two Dart source-contract tests were added. Python tests verify ordering and retained cleanup behavior. Dart tests are added but require Flutter/Dart tooling to execute. This is source-level validation, not runtime fault-injection.
