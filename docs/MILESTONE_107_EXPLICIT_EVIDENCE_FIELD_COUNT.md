# Milestone 107: Explicit Evidence Field Count

The selected-generation evidence digest now begins with a length-prefixed decimal field count, followed by the existing length-prefixed UTF-8 fields.

The field count is computed from `canonicalEvidenceFields.length`, encoded as UTF-8, and prefixed by its own byte length. Each evidence field then continues to use the existing UTF-8 byte-length framing.

This makes the framing self-describing at the sequence level: a verifier or diagnostic parser can determine how many fields belong to the versioned evidence record and reject truncated or trailing field sequences. The domain/version marker remains the first data field after the count prefix.

The digest changes because the count prefix is now part of the hashed bytes. Filesystem verification behavior and destructive capability flags are unchanged. This does not eliminate filesystem TOCTOU races or authorize installation.

## Validation

- Focused Python source-contract tests: 4/4 passed.
- Full Python tooling suite: 539/539 passed.
- Native C++ host tests: 14/14 passed.
- Flutter/Dart tests, analyzer, Android/iOS builds, and physical-device tests: not run unless explicitly reported otherwise.
