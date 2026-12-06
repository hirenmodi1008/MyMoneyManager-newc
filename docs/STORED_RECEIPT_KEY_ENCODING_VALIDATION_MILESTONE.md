# Stored Receipt Key Encoding Validation Milestone

## Changes
- The stored receipt encryption key is now validated as exactly 43 unpadded base64url characters before decoding.
- Only the base64url alphabet (`A-Z`, `a-z`, `0-9`, `_`, `-`) is accepted.
- The decoded representation must be exactly 32 bytes (256 bits).
- If the decoded byte count is unexpectedly wrong, the temporary decoded buffer is cleared before throwing.
- This shared decoder is used by stored-key validation, restore-key reads, and normal attachment key retrieval.

## Validation
- Python source-contract tests are included.
- Dart source-contract tests are included but have not been executed because Flutter/Dart SDK is unavailable.
- This validates the local encoded key representation; it does not prove secure-storage provider integrity or memory zeroization inside Dart/runtime internals.
