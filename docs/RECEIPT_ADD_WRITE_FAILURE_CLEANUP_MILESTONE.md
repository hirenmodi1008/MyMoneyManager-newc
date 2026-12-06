# Receipt Add Write Failure Cleanup Milestone

## Change

`EncryptedAttachmentService.add()` now handles failures from `destination.writeAsBytes()` explicitly. A failed write can leave a partial regular file, so the catch path invokes a shared best-effort cleanup helper before rethrowing the original error. The existing database/audit failure path uses the same helper.

The helper checks the leaf with `FileSystemEntity.type(..., followLinks: false)` and deletes only a regular file. Cleanup errors are swallowed so they do not replace the original write or database error.

## Preserved behavior

- Receipt encryption format, AES-GCM parameters, AAD, and storage paths are unchanged.
- The 15 MiB source-file limit is unchanged.
- The encrypted payload buffer is still cleared in the outer `finally`.

## Validation limits

Python tooling tests validate source contracts only. Dart source-contract tests were added but cannot be run in this environment because the Flutter/Dart SDK is unavailable. No runtime filesystem failure injection, `flutter analyze`, Android/iOS build, or device test is claimed. A filesystem race between path inspection and deletion is not eliminated by this best-effort helper.
