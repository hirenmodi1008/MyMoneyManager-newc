# Receipt Master Password Bound Milestone

## Changes
- Added a shared validation rule for the master password used by portable receipt-key envelope export, import, and standalone decrypt.
- Empty passwords are rejected, and passwords longer than 1,024 UTF-16 code units are rejected before UTF-8 encoding and PBKDF2 processing.
- The maximum permits up to 4,096 UTF-8 bytes, including inputs made from four-byte Unicode characters.
- The PBKDF2 algorithm, iteration count, salt handling, and envelope format are unchanged for accepted passwords.

## Validation
- Python source-contract tests are included.
- Dart source-contract tests are included but have not been executed because Flutter/Dart SDK is unavailable.
- This bounds input size before KDF work; it does not validate password strength or prove end-to-end key portability.
