# Attachment Key Generation Cleanup Milestone

## Changes
- Newly generated 256-bit receipt key bytes are now cleared in a `finally` block, including when secure-storage writes fail.
- A decoded stored key with an invalid length is cleared before the method throws.
- The service continues to reread the key from secure storage after creating it, so the key used by the caller is the persisted value rather than the original temporary buffer.

## Validation
- Python source-contract tests are included.
- Dart source-contract tests are included but have not been executed because Flutter/Dart SDK is unavailable.
- The secure-storage encoded string and the returned `SecretKey` remain managed by Dart/runtime and cannot be reliably zeroized by this change.
