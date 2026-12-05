# Milestone 105: Unambiguous Evidence Digest Framing

The selected-generation final integrity verifier no longer joins evidence fields with newline separators. A filesystem path can contain a newline, so delimiter joining can make distinct field sequences produce the same pre-hash byte sequence.

The verifier now UTF-8 encodes each evidence field, prefixes it with the decimal byte length and a colon, and appends the field bytes to a `BytesBuilder`. The SHA-256 digest is computed over that framed byte sequence. Length is measured in UTF-8 bytes, not Dart string characters, so non-ASCII profile/path values are framed consistently.

This changes the canonical evidence byte format and therefore changes resulting evidence digests. It does not alter the source facts being checked, eliminate filesystem TOCTOU races, or authorize installation. Destructive report capabilities remain disabled.

## Validation

- Focused Python source-contract and framing tests: 3/3 passed.
- Full Python tooling suite: 532/532 passed.
- Native C++ host tests: 14/14 passed.
- Flutter/Dart tests, analyzer, Android/iOS builds, and physical-device tests: not run unless explicitly reported otherwise.
