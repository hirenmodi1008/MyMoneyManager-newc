# Encrypted Attachment Safe Write Milestone

## Changes
- Receipt creation rejects transaction identifiers that are not safe single path components.
- Receipt directories are created one level at a time and each level is verified as a real directory with `followLinks: false`.
- Selected source files are read with a hard 15 MiB cap, then checked against their advertised length to detect changes during the read.
- Plaintext, nonce, and encrypted payload byte buffers are cleared after their respective operations.
- The generated receipt destination is checked as absent without following links before writing.

## Validation
- Python source-contract tests are included.
- Dart source-contract tests are included but were not executed because Flutter/Dart SDK is unavailable.
- The implementation still cannot guarantee an atomic no-follow open or exclusive create on all supported platforms. The destination absence check and subsequent write therefore retain a filesystem race window.
