# Milestone 108: Canonical Parent Directory Evidence Binding

The selected-generation final integrity evidence digest now includes both canonical parent directory paths used by the staging isolation gate:

- `canonical.databaseDirectoryPath`
- `canonical.receiptDirectoryPath`

Previously, the digest included the canonical database file path and canonical receipt directory path, plus the boolean result of the staging-root isolation check. It did not directly include the canonical database parent directory path or the canonical receipt directory parent value used by the check.

The evidence now commits to the actual parent-directory values that participate in `_isSameOrDescendant`, as well as the resulting isolation booleans. This improves audit traceability when reviewing why a staging root was considered outside canonical storage.

The existing field-count prefix, domain/version marker, and length-prefixed UTF-8 framing remain in place. The digest changes because two additional fields are included. This does not remove path-based TOCTOU risks or authorize installation, rollback, deletion, or canonical replacement.

## Validation

- Focused Python source-contract tests: 3/3 passed.
- Full Python tooling suite: 542/542 passed.
- Native C++ host tests: 14/14 passed.
- Flutter/Dart tests, analyzer, Android/iOS builds, and physical-device tests: not run unless explicitly reported otherwise.
