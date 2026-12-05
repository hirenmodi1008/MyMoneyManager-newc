# Portable Key Password Buffer Cleanup

## Changes

- Portable receipt-key export now encodes the verified master password once and passes that byte buffer to PBKDF2.
- Portable receipt-key import does the same.
- The standalone portable receipt-key decrypt helper does the same.
- Each method clears its UTF-8 password byte buffer in a `finally` block, including error paths.
- The portable envelope format, PBKDF2-HMAC-SHA256 iteration count (310,000), HKDF context, and AES-GCM associated data are unchanged.

## Security limitation

This explicitly clears the application-owned UTF-8 byte buffer. The cryptography library may copy password material into `SecretKey` or other runtime-managed objects. Dart does not provide a guarantee that those internal copies are zeroized, so this is best-effort cleanup, not a claim of complete memory zeroization.

## Validation

Python tooling tests include source-contract checks for all three paths and unchanged KDF parameters. The Dart source-contract test is added but is not executed in this environment because Flutter/Dart SDKs are unavailable. No Flutter build or device runtime test is claimed.
