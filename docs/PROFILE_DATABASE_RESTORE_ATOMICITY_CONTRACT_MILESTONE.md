# Profile Database Restore Atomicity Contract Milestone

## Scope

Added source-contract regression coverage for
`SqlCipherProfileDatabaseFactory.restoreEncryptedDatabase`.

The new tests check that the restore implementation:

1. Rejects keys that are not 32 bytes and missing or empty source files.
2. Refuses to proceed when stale stage or rollback artifacts already exist.
3. Copies and validates the staged database before moving the current database.
4. Closes the staged probe connection before replacing the current file.
5. Performs final integrity and embedded-profile validation before deleting
   the rollback copy.
6. Removes a failed replacement and restores the previous database file.
7. Cleans up the stage file and releases the profile mutation gate.
8. Rejects restore while the profile is open, opening, or already mutating.

No production Dart implementation was changed in this milestone.

## Validation limits

The Python tests inspect source ordering and required guards. They do not
execute `restoreEncryptedDatabase`, inject native SQLCipher open/close failures,
or validate filesystem rename behavior on Android/iOS. The Dart/Flutter test
suite and device-level failure injection remain required before release.
