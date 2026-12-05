# Bounded Source File Buffer Cleanup Milestone

## Change

`EncryptedAttachmentService._readBoundedSourceFile` reads a bounded plaintext receipt into a temporary byte buffer and returns a separate `Uint8List` copy. The temporary read buffer is now cleared in an inner `finally` block after the copy is made, or if validation/copying throws. The outer `finally` still closes the file handle.

## Preserved behavior

- The 15 MiB plaintext limit and advertised-length consistency checks are unchanged.
- The caller still receives an independent byte copy.
- The file handle is closed on all paths after it is opened.

## Validation limits

Python tooling checks and Dart source-contract tests were added. Flutter/Dart tests, Flutter builds, and device-level receipt tests were not run because the Flutter/Dart SDK and mobile build toolchains are unavailable in this environment. Clearing this application-owned temporary buffer does not guarantee zeroization of copies managed internally by the Dart runtime or filesystem APIs.
