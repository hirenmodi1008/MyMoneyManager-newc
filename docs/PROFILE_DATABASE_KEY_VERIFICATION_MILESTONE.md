# Profile Database Key Verification Milestone

## Added
- `ProfileDatabaseKeyVerifier` verifies the configured master password before opening any profile database.
- For each profile, it checks for a wrapped key envelope, unwraps the key in memory, opens the corresponding database, verifies handle ownership, runs the database integrity check, and closes the handle.
- Active and archived profiles can be included or excluded.
- Results distinguish verified, missing envelope, and failed profiles. Errors are retained per profile and do not stop verification of later profiles.
- The verifier is read-only: it does not create, rewrite, migrate, or delete databases or key envelopes.
- Unit-test source covers successful verification and wrong-password early abort.

## Important limitations
- The verifier is a service and is not yet connected to the migration dashboard UI.
- A successful verification proves that the current key opened the database and that the implemented integrity/profile metadata checks passed. It does not prove recovery from device loss, backup correctness, or resistance to a compromised operating system.
- Flutter build, analyzer, unit tests, and device integration tests have not been run in this environment. ZIP integrity alone is not a build verification.
