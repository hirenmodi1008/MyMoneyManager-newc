# Milestone 109: Evidence Schema v2 and Canonical Path Uniqueness

This milestone corrects the canonical path evidence field set and advances its domain/version marker.

## Changes

- Removed a duplicate `canonical.receiptDirectoryPath` entry from `canonicalEvidenceFields`.
- Kept each canonical parent path exactly once: `canonical.databaseDirectoryPath` and `canonical.receiptDirectoryPath`.
- Advanced the evidence domain marker from `MyMoneyManager.SelectedGenerationFinalIntegrityEvidence.v1` to `.v2` so the changed field schema is explicitly versioned.

The evidence digest remains domain-separated, count-prefixed, and length-prefixed by UTF-8 byte length. The digest value changes because the field list and schema marker changed.

## Safety and limitations

This is an evidence-format correction only. It does not make path-based checks race-free, does not add atomic directory replacement, and does not enable destructive restore, rollback, deletion, or canonical replacement. Restore execution remains disabled.

## Validation

- Focused source-contract tests: 3/3 passed.
- Full Python tooling suite: 545/545 passed.
- Native C++ host tests: 14/14 passed.
- Flutter/Dart tests, analyzer, Android/iOS builds, and physical-device tests: not run unless explicitly reported otherwise.
