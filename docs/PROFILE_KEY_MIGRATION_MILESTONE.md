# Profile Key Migration Milestone

## Scope

Adds `ProfileKeyMigrator` to migrate a profile's legacy key from `ProfileKeyStore` into the master-password-wrapped AES-256-GCM envelope store.

## Safety behavior

- Verifies the master password before touching key material.
- Requires a legacy key of exactly 32 bytes.
- Writes the wrapped envelope before deleting the legacy key.
- Reads the envelope back, decrypts it, and compares the result with the legacy key using a constant-time comparison.
- Deletes the legacy key only after successful verification.
- Supports retry when the envelope was written but legacy-key deletion previously failed.
- Leaves the legacy key untouched when password verification or envelope verification fails.
- Does not rewrite the SQLCipher database file; the same database key is retained, so the encrypted database contents are not transformed.

## Explicit limitations

- The caller must enumerate existing profile IDs and invoke migration for each profile.
- This milestone does not change the app's profile-list startup flow or automatically migrate profiles.
- It does not migrate the master credential format, recovery envelope, registry key, or biometric enrollment.
- It does not delete legacy keys from devices until this migrator is explicitly run.
- Flutter build, analyzer, and tests have not been run in this environment. Test source is included.
