# Receipt Key Envelope Size Bound Milestone

## Changes
- Added one shared input guard for encoded portable and recovery-key-protected receipt key envelopes.
- Empty envelopes and values longer than 4,096 characters are rejected before base64 decoding, JSON parsing, recovery-key decoding, or PBKDF2 work.
- Applied the same bound to local portable-key import, recovery-key import, and the standalone portable-envelope decrypt helper.

## Rationale
The envelope formats contain only fixed-size cryptographic fields and a small set of metadata fields. A 4,096-character encoded limit leaves room for the defined payload while preventing arbitrarily large untrusted strings from triggering large decoding allocations.

## Validation
- Python source-contract tests are included.
- Dart source-contract tests are included but were not executed because the Flutter/Dart SDK is unavailable.
- This is an input-allocation bound, not a replacement for cryptographic authentication or a runtime test of malformed-envelope handling.
