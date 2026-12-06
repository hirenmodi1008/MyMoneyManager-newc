# Recovery Key Encoding Validation Milestone

## Changes
- Recovery keys are trimmed, then required to contain exactly 43 unpadded base64url characters.
- The accepted alphabet is restricted to ASCII letters, digits, underscore, and hyphen before decoding.
- The decoded recovery key must contain exactly 32 bytes (256 bits).
- If a decoded buffer has an unexpected length, it is cleared before the method throws.
- A valid decoded buffer is returned to the existing import/export caller, which already clears it in its `finally` block.

## Validation
- Python source-contract tests are included.
- Dart source-contract tests are included but have not been executed because Flutter/Dart SDK is unavailable.
- This validates encoding shape and buffer cleanup on invalid length; it does not prove recovery workflow interoperability or runtime cryptographic correctness.
