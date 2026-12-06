# Milestone 34: Selected Receipts Installation Readiness Gate

## Scope

Adds a read-only readiness gate after private receipt archive extraction and native durability verification. The gate revalidates the profile and transaction identity, authorization and evidence-binding digests, transaction-preparation digest, extraction digest, native durability evidence digest, staged archive fingerprint, extracted receipt manifest, canonical-path isolation, and the exact six-snapshot native journal head.

## Safety boundary

The resulting immutable report is evidence for a later, separately authorized installation stage only. It cannot install receipts, replace the canonical receipt directory, install the database, append the journal, roll back, unlock a profile, or delete artifacts. This milestone performs no canonical filesystem mutation and no journal write.

## Verification limits

The gate rehashes the extracted tree at readiness time. The native durability evidence still reflects source-reported native fsync operations, not a demonstrated power-loss test. Native traversal uses path-based filesystem operations and does not eliminate every theoretical time-of-check/time-of-use race. Dart/Flutter tests, analyzer, formatter, Android/iOS builds, native device tests, and power-loss tests require SDK/device environments and remain unverified unless separately run.

## Compatibility correction

Corrected the previous extraction stager's preparation-digest reconstruction so it includes the private staging-root path, matching the preparation digest produced by Milestone 31. Removed a duplicated closing expression that was a Dart syntax error. Without these corrections, extraction could not correctly validate the preparation artifact.
