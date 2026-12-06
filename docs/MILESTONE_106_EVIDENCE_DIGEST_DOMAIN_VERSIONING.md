# Milestone 106: Evidence Digest Domain Separation and Schema Versioning

The canonical selected-generation integrity evidence now starts with the fixed domain marker:

`MyMoneyManager.SelectedGenerationFinalIntegrityEvidence.v1`

The marker is encoded as the first length-prefixed UTF-8 field before profile, plan, path, fingerprint, and verification outcome fields.

This provides explicit domain separation so the same sequence of later values used in another digest context cannot silently be treated as this evidence format. The `.v1` suffix also gives future format changes a clear version boundary. A future incompatible evidence schema should use a new version marker rather than silently reinterpreting existing digest bytes.

The existing length-prefixed UTF-8 framing remains unchanged. This changes the digest input and therefore the resulting evidence digest values. It does not alter filesystem checks, eliminate TOCTOU races, or authorize installation. Destructive report capabilities remain disabled.

## Validation

- Focused Python source-contract tests: 3/3 passed.
- Full Python tooling suite: 535/535 passed.
- Native C++ host tests: 14/14 passed.
- Flutter/Dart tests, analyzer, Android/iOS builds, and physical-device tests: not run unless explicitly reported otherwise.
