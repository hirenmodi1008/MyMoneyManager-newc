# Restore Rollback Artifact Inventory Milestone

## Added
- Crash-recovery journal inspection now exposes the validated rollback database and receipt-directory paths, plus the `had_database` flag.
- Recovery decision preflight can now locate the previous receipt directory using only the path validated by the journal scanner.
- `RestoreRollbackReceiptInventoryBuilder` produces a sorted inventory of rollback receipt files with relative path, byte length and SHA-256 fingerprint.
- Inventory comparison detects missing, added, renamed, truncated or changed receipt files.
- Symbolic links and unsafe relative paths are rejected.

## Security boundary
SHA-256 inventory fingerprints detect accidental or later changes only when compared against a trusted expected inventory. They are not a MAC or signature and do not authenticate a directory against an attacker who can replace both files and inventory. Every receipt still requires AES-256-GCM authentication using the correct profile receipt key, and the rollback SQLCipher database still requires opening with the correct profile database key, integrity checks, foreign-key checks and embedded profile-ID verification.

## Still not implemented
- No rollback database decryption/authentication in this inventory builder.
- No automatic restore or file mutation.
- No journal signing/authentication.
- No explicit recovery executor or cleanup.
- Build, analyzer, unit tests and device tests were not run because Flutter SDK is unavailable.
