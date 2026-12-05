# Restore Compensation Rollback Readiness Verifier

## Scope

Adds a concrete read-only verifier and connects it to the existing
`Review interrupted restore` screen.

The verifier:
- checks that the recovery marker is a regular file and matches the expected
  SHA-256 fingerprint (maximum 64 KiB);
- checks the live SQLCipher database and receipt root are regular filesystem
  entries and staging is a separate real directory;
- computes a streaming SHA-256 fingerprint and byte length for the encrypted
  database;
- walks the receipt tree without following links, rejects special entries,
  applies file-count and total-size limits, and computes a deterministic
  receipt manifest fingerprint;
- runs `RestoreRollbackCryptoAuthenticator` to verify SQLCipher integrity,
  foreign-key integrity, profile identity, and AES-GCM authentication for
  every referenced receipt;
- rechecks database, receipt-manifest, and marker fingerprints after
  authentication to detect ordinary concurrent changes.

## UI integration

The recovery marker card now offers `Verify live database and receipt backup`.
It requests the master password, verifies it, unwraps the profile database
key, obtains the receipt key, and runs the verifier. Keys are cleared from the
temporary lists in a `finally` block.

The screen displays database and receipt authentication, file lengths,
fingerprints, receipt count, staging isolation, and journal durability status.

## Deliberate fail-closed limit

`journalDurablyPersisted` is always false. The existing JSONL transaction
journal store uses Dart `RandomAccessFile.flush()`, which is not a portable
native file-fsync plus parent-directory-fsync guarantee. Therefore this
verifier does **not** make `RollbackReadinessEvidence.complete` true and cannot
enable execution approval. The UI explicitly displays `NOT VERIFIED` and
explains why approval remains blocked.

A production-native journal persistence adapter must be implemented and
validated on supported Android/iOS filesystems before this flag can be enabled.

## Validation status

Python source-contract tests passed. Dart tests, Flutter analysis, Kotlin/Swift
builds, Android/iOS builds, and real-device concurrent-write/crash tests remain
unverified because SDK-equipped runners are unavailable.
